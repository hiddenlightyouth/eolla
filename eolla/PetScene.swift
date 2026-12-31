import SwiftUI
import SceneKit
import os

// 펫 색 아홉 가지. 원본 시안의 여섯 색에 노랑, 갈색, 회색을 더했다. 색이 확실하게 자기주장을 하는 쪽을 골랐다.
// 펫에는 이 색을 그대로 칠하지 않고 PetTint 규칙(원본 시안의 paint)으로 몸, 줄무늬, 배를 같은 색상의 단계로 칠한다.
struct PetPalette {
    static let colors: [(id: String, name: LocalizedStringResource, color: NSColor)] = [
        ("blue", "파랑", hex(0x2E90FA)),
        ("iris", "보라", hex(0x7A5AF8)),
        ("rose", "분홍", hex(0xEE46BC)),
        ("ember", "주황", hex(0xEF6820)),
        ("butter", "노랑", hex(0xF0A70A)),
        ("grove", "초록", hex(0x16B364)),
        ("ocean", "청록", hex(0x0BA5C0)),
        ("cocoa", "갈색", hex(0xA8683F)),
        ("slate", "회색", hex(0x5B6573))
    ]
    static let defaultID = "grove"
    // 이전 버전에서 쓰던 색 이름을 지금 팔레트의 가장 가까운 색으로 읽는다. 모르는 값은 기본색이다.
    private static let legacy = ["clay": "ember", "sage": "grove", "mint": "ocean", "sky": "blue", "lavender": "iris", "peach": "rose", "apricot": "ember"]
    static func recognizes(_ id: String) -> Bool { legacy[id] != nil || colors.contains { $0.id == id } }

    static func resolve(_ id: String) -> String {
        let known = legacy[id] ?? id
        return colors.contains { $0.id == known } ? known : defaultID
    }
    static func color(_ id: String) -> NSColor { colors.first { $0.id == resolve(id) }?.color ?? colors[0].color }
    static func random() -> String { colors.randomElement()!.id }

    private static func hex(_ value: Int) -> NSColor {
        NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

// 팔레트 색 하나에서 부위별 색을 만든다. 어느 색이든 같은 비율이라 한 가족으로 보인다.
struct PetTint {
    private(set) var body, stripe, belly, shell, dark, eye, line, ground: NSColor
    // 품종 털색(모델 JSON의 coat)에만 있는 색 역할: 귀와 얼룩(mark), 발가락 선(toe), 코(nose), 귀 안쪽(earIn).
    private(set) var extra: [String: NSColor] = [:]

    // tone은 종마다 다른 몸 톤(채도 배율 s, 밝기 더하기 l)이다. 예: 코모도는 채도를 낮추고 조금 어둡게.
    // 유료로 고른 알의 색 이름. 색은 펫 색(9색) 그대로이고, 앞면에 금빛 별(badge)이 보인다(docs/eolla-rules.md 6절).
    static func paidEgg(_ color: String) -> String { "paid:" + color }

    init(_ id: String, tone: [String: Float]? = nil) {
        let id = id.hasPrefix("paid:") ? String(id.dropFirst(5)) : id
        // "종/털색": 종족 파일의 털색으로 칠한다(고양이, 강아지, 도마뱀 모두). 그 밖의 이름은 예전 9색 팔레트(아이콘, 작업실).
        if let slash = id.firstIndex(of: "/"), let coat = PetContent.color(species: String(id[..<slash]), String(id[id.index(after: slash)...]))?.coat,
           let base = coat["body"].flatMap(Self.hex) {
            self.init(base: base, coat: coat)
        } else {
            self.init(palette: id, tone: tone)
        }
    }

    // 예전 9색 팔레트로 칠한다(앱 아이콘 생성기, 펫 작업실).
    private init(palette id: String, tone: [String: Float]?) {
        var (h, s, l) = Self.hsl(PetPalette.color(id))
        s = min(1, s * CGFloat(tone?["s"] ?? 1))
        l += CGFloat(tone?["l"] ?? 0)
        // 몸은 중간 밝기로 눌러 일러스트처럼 차분하게 한다. 원본 시안은 three.js의 톤 보정 덕분에 더 차분했으므로,
        // SceneKit에서 같은 인상이 나도록 채도를 조금 더 덜어 낸다.
        // 노랑은 같은 밝기로 누르면 겨자색처럼 탁해져서 밝게 둔다.
        // 회색(채도가 낮은 색)은 채도를 덜어 내면 색이 빠진 것처럼 보여서 오히려 조금 더하고, 밝기는 다른 색과 같은 중간 밝기로 둔다.
        let yellow = h > 0.1 && h < 0.17 && s > 0.5
        let gray = s < 0.25
        body = Self.color(h, s * 0.72 * (yellow ? 0.8 : gray ? 1.5 : 0.7), yellow ? 0.56 : min(0.54, max(0.44, l - 0.06)))
        stripe = Self.color(h, s * 0.62 * 0.8, 0.7)
        belly = Self.color(h, min(1, s * 0.85) * 0.62, 0.79)
        // 알 껍질은 배보다 조금 진한 같은 색상의 파스텔이다.
        shell = Self.color(h, s * 0.62, 0.8)
        dark = Self.color(h, s * 0.6, 0.3)
        eye = Self.color(h, 0.45, 0.1)
        line = Self.color(h, 0.45, 0.14)
        ground = Self.color(h, s * 0.55, 0.32)
    }

    // 털색 하나(몸색과 색 역할별 덮어쓰기)로 칠한다. 정하지 않은 역할은 몸색에서 만든다:
    // 배는 밝게, 줄무늬와 얼룩(mark)은 진하게, 발가락 선은 배와 몸 사이, 알 껍질은 밝은 파스텔.
    // 아주 밝은 몸(흰 털)의 알은 점이 묻히므로 줄무늬 색으로 점을 찍는다. 눈과 선은 몸색의 색상으로 아주 짙게(얼굴 공식).
    private init(base: NSColor, coat: [String: String]) {
        // 흰 털은 따뜻한 크림으로 조금 내린다. 너무 하얀 몸은 밝은 바탕화면에서 윤곽이 사라졌다(2026-11-22, 디자인 점검. docs/eolla-rules.md 6절).
        let (h, s, l) = Self.cream(Self.hsl(base))
        body = Self.color(h, s, l)
        belly = coat["belly"].flatMap(Self.hex) ?? Self.color(h, s * 0.55, min(0.95, l + 0.28))
        // 무늬와 얼룩은 몸보다 진하되 채도에 상한을 둔다. 상한이 없으면 쨍한 몸색의 무늬가 원색처럼 튀었다.
        stripe = coat["stripe"].flatMap(Self.hex) ?? Self.color(h, min(0.6, s * 0.85), max(0.2, l - 0.18))
        shell = Self.color(h, s * 0.7, min(0.92, max(0.8, l + 0.2)))
        dark = Self.color(h, s * 0.6, 0.3)
        eye = Self.color(h, min(0.45, s), 0.1)
        line = Self.color(h, min(0.45, s), 0.14)
        ground = Self.color(h, s * 0.55, 0.32)
        extra["mark"] = coat["mark"].flatMap(Self.hex) ?? Self.color(h, min(0.6, s * 0.85), max(0.22, l - 0.13))
        extra["toe"] = coat["toe"].flatMap(Self.hex) ?? Self.color(h, s * 0.45, min(0.88, l + 0.14))
        extra["earIn"] = Self.color(0.98, 0.42, 0.79)
        if l > 0.85 { extra["eggSpot"] = stripe }
        for (slot, value) in coat where !["body", "belly", "stripe", "mark", "toe"].contains(slot) {
            if let color = Self.hex(value) { extra[slot] = color }
        }
    }

    // 모델의 포인트 색(모델 JSON coat: 고양이 분홍 코, 차우차우 검은 코 등)을 털색 위에 얹는다.
    // 값이 RRGGBB면 고정 색, body, belly, stripe, mark면 그 역할 색을 그대로 쓴다(웰시코기 귀는 몸색).
    init(_ id: String, tone: [String: Float]? = nil, coat: [String: String]?) {
        self.init(id, tone: tone)
        guard let coat else { return }
        let roles: [String: NSColor] = ["body": body, "belly": belly, "stripe": stripe, "mark": extra["mark"] ?? stripe, "dark": dark]
        for (slot, value) in coat {
            guard let color = roles[value] ?? Self.hex(value) else { continue }
            switch slot {
            case "body": body = color
            case "belly": belly = color
            case "stripe": stripe = color
            default: extra[slot] = color
            }
        }
    }

    private static func cream(_ hsl: (CGFloat, CGFloat, CGFloat)) -> (CGFloat, CGFloat, CGFloat) {
        let (h, s, l) = hsl
        guard l > 0.86 else { return hsl }
        return (s < 0.15 ? 0.1 : h, max(s, 0.28), 0.86)
    }

    private static func hex(_ value: String) -> NSColor? {
        guard value.count == 6, let n = Int(value, radix: 16) else { return nil }
        return NSColor(srgbRed: CGFloat((n >> 16) & 255) / 255, green: CGFloat((n >> 8) & 255) / 255, blue: CGFloat(n & 255) / 255, alpha: 1)
    }

    // 볼과 혀는 펫 색과 상관없는 고정 색이다. 볼은 얼굴에서 가장 눈에 띄는 진한 분홍(EC7A88, docs/eolla-rules.md 5절).
    static let cheek = NSColor(srgbRed: 0.925, green: 0.478, blue: 0.533, alpha: 1)
    static let tongue = NSColor(srgbRed: 0.9, green: 0.36, blue: 0.45, alpha: 1)
    // 희귀한 친구의 금빛 줄무늬.
    static let rareStripe = NSColor(srgbRed: 0.93, green: 0.76, blue: 0.39, alpha: 1)

    // 블록의 색 역할(slot)마다 칠할 색. 앱과 아이콘 생성기가 같은 규칙을 쓴다.
    func color(slot: String, egg: Bool = false, rare: Bool = false) -> NSColor {
        switch slot {
        case "belly": egg ? shell : belly
        case "body" where egg: extra["eggSpot"] ?? body
        case "stripe": rare ? Self.rareStripe : stripe
        case "eye": eye
        case "line": line
        case "cheek": Self.cheek
        case "gold": Self.rareStripe
        case "tongue": extra["tongue"] ?? Self.tongue
        case "dark": dark
        default: extra[slot] ?? body
        }
    }

    // 자기 색으로 은은하게 밝히는 정도. 배와 줄무늬는 정면을 보는 면이 많아 빛을 덜 받아 탁해지고, 볼은 그늘에 묻히지 않게 한다.
    static func glow(slot: String) -> CGFloat {
        switch slot {
        case "belly": 0.16
        case "stripe", "cheek": 0.12
        default: 0
        }
    }

    // 재질 이름. 뒤에 있을수록 겹친 자리에서 위에 그려진다.
    // carapace, rim, streak, moss, moss2는 거북의 등딱지, 테, 대모 무늬(설카타는 나이테), 이끼다(종족 파일 털색에 있는 색).
    // snout는 물범의 주둥이 색이고, 참새의 흰 얼굴과 올빼미의 얼굴판 색이다.
    // coral, coral2, coral3, fish는 산호 정원 거북의 분홍 가지 산호, 노란 뇌 산호, 보라 말미잘, 물고기다.
    // back은 물범의 등 그림자 색(몸보다 살짝 진하다)이고, 참새의 밤색 모자와 올빼미의 날개 색이다.
    // 독수리는 snout과 back을 흰 머리와 갈기에, rim을 노란 홍채에 쓴다. 올빼미는 rim을 얼굴판 테두리에, streak를 배의 짧은 줄과 날개 아랫면 띠에 쓴다.
    static let slots = ["body", "belly", "stripe", "mark", "toe", "dark", "earIn", "cheek", "nose", "line", "eye", "tongue", "gold", "carapace", "rim", "streak", "moss", "moss2", "snout", "coral", "coral2", "coral3", "fish", "leaf", "back"]

    private static func hsl(_ color: NSColor) -> (CGFloat, CGFloat, CGFloat) {
        let c = color.usingColorSpace(.sRGB) ?? color
        let r = c.redComponent, g = c.greenComponent, b = c.blueComponent
        let high = max(r, g, b), low = min(r, g, b)
        let l = (high + low) / 2
        guard high != low else { return (0, 0, l) }
        let d = high - low
        let s = l > 0.5 ? d / (2 - high - low) : d / (high + low)
        let h: CGFloat
        switch high {
        case r: h = ((g - b) / d + (g < b ? 6 : 0)) / 6
        case g: h = ((b - r) / d + 2) / 6
        default: h = ((r - g) / d + 4) / 6
        }
        return (h, s, l)
    }

    private static func color(_ h: CGFloat, _ s: CGFloat, _ l: CGFloat) -> NSColor {
        let s = min(1, max(0, s)), l = min(1, max(0, l))
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        func channel(_ t: CGFloat) -> CGFloat {
            let t = t < 0 ? t + 1 : t > 1 ? t - 1 : t
            if t < 1 / 6 { return p + (q - p) * 6 * t }
            if t < 1 / 2 { return q }
            if t < 2 / 3 { return p + (q - p) * (2 / 3 - t) * 6 }
            return p
        }
        return NSColor(srgbRed: channel(h + 1 / 3), green: channel(h), blue: channel(h - 1 / 3), alpha: 1)
    }
}

// 먹이 블록 모델(food-models.json). 펫과 달리 칸마다 고유 색(c, 16진수)을 가진다.
struct FoodModel: Decodable {
    struct Cell: Decodable {
        let p: [Float]
        let s: [Float]
        let c: String
    }
    let id: String
    let cells: [Cell]
    // 갈매기가 부리로 물어 든 조각의 바탕색과 골 색(PetSceneController.hold). 마시는 물에는 없다.
    let piece: [String]?
    // 음식을 담은 접시의 높이(칸). 갈매기가 부리를 접시 밑까지 숙이지 않게 한다. 바닥에 놓인 음식에는 없다. 올빼미는 그런 음식을 통째로 물어 올려 삼킨다.
    let dish: Float?
    // 갈매기에게 하나씩 튀어 오르는 간식(새우 과자)이면 튀어 나오는 자리다. 갈매기가 뛰어올라 공중에서 받아먹는다(PetSceneController.gullEats).
    let toss: [Float]?

    static let all: [FoodModel] = {
        guard let url = Bundle.main.url(forResource: "food-models", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let models = try? JSONDecoder().decode([FoodModel].self, from: data) else { return [] }
        return models
    }()

    private static var templates: [String: SCNNode] = [:]

    // 같은 색 칸을 한 재질로 묶고 노드 하나로 합친다. 장면마다 도형을 따로 갖는다(sceneCopy). 조명은 받되 클릭 판정에서는 빠진다(PetEffects.foodMask).
    func node() -> SCNNode {
        if let ready = Self.templates[id] { return ready.sceneCopy() }
        let group = SCNNode()
        var materials: [String: SCNMaterial] = [:]
        for cell in cells {
            let material = materials[cell.c] ?? {
                let material = SCNMaterial()
                material.lightingModel = .lambert
                let value = Int(cell.c, radix: 16) ?? 0
                material.diffuse.contents = NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255, green: CGFloat((value >> 8) & 0xFF) / 255, blue: CGFloat(value & 0xFF) / 255, alpha: 1)
                return material
            }()
            materials[cell.c] = material
            let box = SCNBox(width: CGFloat(cell.s[0]), height: CGFloat(cell.s[1]), length: CGFloat(cell.s[2]), chamferRadius: 0)
            box.materials = [material]
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(cell.p[0], cell.p[1], cell.p[2])
            group.addChildNode(node)
        }
        let merged = group.flattenedClone()
        merged.categoryBitMask = PetEffects.foodMask
        Self.templates[id] = merged
        return merged.sceneCopy()
    }
}

// 메인 스레드 밖에서도 풀 수 있게 격리하지 않는다. 바탕화면 장면이 다음에 쓸 자세 모델을 백그라운드에서 미리 푼다(PetSceneController.predecode).
nonisolated struct VoxelModel: Decodable, Sendable {
    nonisolated struct Cell: Sendable {
        let p: [Float]
        let s: [Float]
        let slot: String
        let part: String
        let r: [Float]?
    }
    let id: String
    let name: String
    let yaw: Float
    let tone: [String: Float]?
    // 성장 단계(egg, baby, little, grown). 카메라 거리처럼 단계마다 다른 값을 고를 때 쓴다.
    let stage: String?
    // 품종 털색(색 역할별 RRGGBB). 없으면 알 색 팔레트로 칠한다(도마뱀).
    let coat: [String: String]?
    // 품종 버릇 동작 이름(PetSceneController.playQuirk). 버릇이 없는 종(도마뱀, 육지거북)은 비어 있다.
    let quirk: String?
    // 움직이는 방식. "swim"이면 걸을 때 바닥에서 떠올라 지느러미를 저으며 헤엄친다(바다거북). "undulate"와 "lie"는 배를 대고 기어간다(물범).
    // "hop"이면 두 발을 모아 콩콩 뛰고(참새), "strut"이면 두 발을 번갈아 느긋하게 내디디고(독수리), "swagger"이면 가슴을 내밀고 성큼성큼 걷고(갈매기, 자세는 PetGull이 만든다),
    // "toddle"이면 짧은 다리로 뒤뚱뒤뚱 걷는다(올빼미). 이 넷은 새라서 날기도 한다(PetSceneController.flight). 없으면 네 발로 걷는다.
    let gait: String?
    // 들고 세게 흔들면 꼬리가 떨어지는 종족(도마뱀). 없으면 꼬리가 떨어지지 않는다.
    let sheds: Bool?
    let pivots: [String: [Float]]
    let cells: [Cell]
    // 등 위 친구(buddy 부위: 숲 정원 거북의 새, 산호 정원 거북의 물고기)가 다닐 길. 생성기(scripts/models/buddy.mjs)가 부딪히지 않게 미리 계산한다.
    // center는 친구가 도는 중심(모델 좌표), path는 [x, y, z, yaw, 걸리는 초, 포물선 높이]의 목록이고 끝에서 처음으로 돈다.
    // loops는 같은 첫 점에서 시작해 돌아오는 길 여럿이다(첫 길은 path와 같다). 한 바퀴를 마칠 때마다 다음 길을 무작위로 고른다.
    nonisolated struct Buddy: Decodable, Sendable {
        let kind: String
        let center: [Float]
        let path: [[Float]]
        let loops: [[[Float]]]?

        // 길 번호의 길. 없으면 path.
        func loop(_ index: Int) -> [[Float]] {
            guard let loops, loops.indices.contains(index) else { return path }
            return loops[index]
        }
    }
    let buddy: Buddy?

    // 파일은 압축 형식이다(2026-11-25, EOLLA-43, scripts/models/build.mjs의 compact). 칸 종류 표(kinds)와,
    // 같은 종류가 이어지는 칸 묶음(runs: [종류 번호, x, y, z, x, y, z, ...])을 읽어 예전과 같은 순서의 칸 목록으로 되살린다.
    // 크기가 없으면 [1, 1, 1], 회전이 없으면 nil이다. 숫자 글자는 예전과 같아서 풀린 값도 비트까지 같다.
    private enum CodingKeys: String, CodingKey { case id, name, yaw, tone, stage, coat, quirk, gait, sheds, pivots, kinds, runs, buddy }
    private struct Kind: Decodable {
        let part: String
        let slot: String
        let s: [Float]?
        let r: [Float]?
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        yaw = try container.decode(Float.self, forKey: .yaw)
        tone = try container.decodeIfPresent([String: Float].self, forKey: .tone)
        stage = try container.decodeIfPresent(String.self, forKey: .stage)
        coat = try container.decodeIfPresent([String: String].self, forKey: .coat)
        quirk = try container.decodeIfPresent(String.self, forKey: .quirk)
        gait = try container.decodeIfPresent(String.self, forKey: .gait)
        sheds = try container.decodeIfPresent(Bool.self, forKey: .sheds)
        pivots = try container.decode([String: [Float]].self, forKey: .pivots)
        buddy = try container.decodeIfPresent(Buddy.self, forKey: .buddy)
        let kinds = try container.decode([Kind].self, forKey: .kinds)
        let runs = try container.decode([[Float]].self, forKey: .runs)
        let unit: [Float] = [1, 1, 1]
        var cells: [Cell] = []
        cells.reserveCapacity(runs.reduce(0) { $0 + $1.count / 3 })
        for run in runs {
            guard let first = run.first, let index = Int(exactly: first), kinds.indices.contains(index), run.count % 3 == 1 else {
                throw DecodingError.dataCorruptedError(forKey: .runs, in: container, debugDescription: "칸 묶음 형식이 맞지 않는다")
            }
            let kind = kinds[index]
            var at = 1
            while at < run.count {
                cells.append(Cell(p: [run[at], run[at + 1], run[at + 2]], s: kind.s ?? unit, slot: kind.slot, part: kind.part, r: kind.r))
                at += 3
            }
        }
        self.cells = cells
    }

    // 모델 배열 JSON을 풀지 않고 훑어서 모델마다 바이트 조각으로 나눈다. 이름은 조각 맨 앞의 "id" 값에서 읽는다.
    // 생성기(scripts/models/build.mjs)는 JSON.stringify로 id를 맨 앞에 쓴다. 다른 순서면 그 조각만 풀어 이름을 얻는다.
    nonisolated static func split(_ data: Data) -> (order: [String], ranges: [String: Data]) {
        var spans: [Range<Int>] = []
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return }
            let count = raw.count
            var depth = 0, start = -1, inString = false, escaped = false
            var index = -1
            while index + 1 < count {
                index += 1
                let byte = base[index]
                if inString {
                    if escaped { escaped = false } else if byte == 0x5C { escaped = true } else if byte == 0x22 { inString = false }
                    continue
                }
                switch byte {
                case 0x22: inString = true
                case 0x7B, 0x5B:
                    if byte == 0x7B, depth == 1 { start = index }
                    depth += 1
                case 0x7D, 0x5D:
                    depth -= 1
                    if byte == 0x7D, depth == 1, start >= 0 {
                        spans.append(start..<(index + 1))
                        start = -1
                    }
                default: break
                }
            }
        }
        struct Head: Decodable { let id: String }
        let prefix = Array(#"{"id":""#.utf8)
        var order: [String] = []
        var ranges: [String: Data] = [:]
        for span in spans {
            let slice = data[span]
            var id: String?
            if slice.starts(with: prefix), let end = slice.dropFirst(prefix.count).firstIndex(of: 0x22) {
                id = String(decoding: slice[slice.startIndex + prefix.count..<end], as: UTF8.self)
            } else {
                id = (try? JSONDecoder().decode(Head.self, from: slice))?.id
            }
            guard let id, ranges[id] == nil else { continue }
            order.append(id)
            ranges[id] = slice
        }
        return (order, ranges)
    }
}

// CADisplayLink는 NSObject 대상과 선택자가 필요하다.
final class FrameLink: NSObject {
    // 받는 시각은 이 프레임이 화면에 나올 시각(targetTimestamp)이다. 불린 시각으로 자세를 계산하면
    // 메인 스레드가 조금만 늦어도 프레임마다 간격이 달라져 화면에서는 고른 박자로 나오는 움직임이 들쭉날쭉했다(EOLLA-291).
    var onFrame: ((CFTimeInterval) -> Void)?
    @objc func step(_ link: CADisplayLink) { onFrame?(link.targetTimestamp) }
}

@MainActor
final class PetSceneController {
    // 모델 파일(pet-models.json, 287개, 약 3.9MB의 압축 형식)은 한 번에 풀지 않는다(앱 최적화, 2026-11-17).
    // 전에는 처음 쓸 때 모두 풀어서 메인 스레드가 0.4초쯤 멈추고 쓰지 않는 모델까지 메모리에 올렸다.
    // 이제 파일을 메모리에 비추기만(mapped) 하고, 한 번 훑어 모델마다 바이트 범위와 이름만 적어 둔다. 모델은 처음 찾을 때 그것만 풀어 기억한다.
    private static let source: (order: [String], ranges: [String: Data]) = {
        guard let url = Bundle.main.url(forResource: "pet-models", withExtension: "json"),
              let data = try? Data(contentsOf: url, options: .alwaysMapped) else { return ([], [:]) }
        return VoxelModel.split(data)
    }()
    private static var decoded: [String: VoxelModel] = [:]
    // 모든 모델 이름(파일 순서). 디버그 창의 모델 고르기에 쓴다.
    static var modelIDs: [String] { source.order }
    // 이름으로 찾는다. 돌아다니기와 장면 갱신이 자주 묻는다. 처음 한 번만 풀고 그 뒤로는 기억한 것을 준다.
    static func model(_ id: String) -> VoxelModel? {
        if let model = decoded[id] { return model }
        guard let slice = source.ranges[id], let model = decode(slice) else { return nil }
        decoded[id] = model
        return model
    }
    nonisolated private static func decode(_ slice: Data) -> VoxelModel? { try? JSONDecoder().decode(VoxelModel.self, from: slice) }
    // 아직 풀지 않은 모델을 백그라운드에서 풀어 기억하고 메인 스레드에서 done을 부른다. 모델 하나를 푸는 데 3에서 10ms가 든다.
    // 바탕화면 펫이 자세나 단계를 바꾸는 프레임에서 이 시간이 빠지도록 미리 풀어 둔다(앱 최적화 4차, EOLLA-42).
    static func predecode(_ ids: [String], then done: @escaping @MainActor @Sendable () -> Void) {
        let work = ids.filter { decoded[$0] == nil }.compactMap { id in source.ranges[id].map { (id, $0) } }
        guard !work.isEmpty else { done(); return }
        DispatchQueue.global(qos: .userInitiated).async {
            let models = work.compactMap { id, slice in decode(slice).map { (id, $0) } }
            DispatchQueue.main.async {
                for (id, model) in models where decoded[id] == nil { decoded[id] = model }
                done()
            }
        }
    }
    static func hasModel(_ id: String) -> Bool { source.ranges[id] != nil }
    // 마을은 펫 수십 마리의 모델을 백그라운드에서 풀어 도형으로 굽고 바로 버린다(VillageCaster). 여기에 기억해 두면 창을 닫을 때까지 수십 MB가 남는다.
    static func unpacker(_ id: String) -> (@Sendable () -> VoxelModel?)? {
        guard let slice = source.ranges[id] else { return nil }
        return { decode(slice) }
    }
    // 새가 나는 모습. 새가 아니면 nil이다. 바탕화면에서 나는 길을 정할 때 쓴다(DesktopPetController.takeOff).
    static func flight(_ id: String) -> PetFlight.Style? {
        switch model(id)?.gait {
        case "hop": .sparrow
        case "strut": .eagle
        case "swagger": .gull
        case "toddle": .owl
        default: nil
        }
    }
    static func flies(_ id: String) -> Bool { flight(id) != nil }
    // 두 발을 모아 콩콩 뛰는 새(참새)인지.
    static func hops(_ id: String) -> Bool { flight(id) == .sparrow }
    // 바탕화면에서 걷는 빠르기(크기 1일 때 초당 pt). 독수리는 서두르지 않고, 갈매기는 어릴수록 종종걸음으로 간다. 올빼미는 다리가 짧아 뒤뚱뒤뚱 느리게 걷는다.
    // 걸음 그림(strut, toddle, PetGull)이 같은 값으로 발을 바닥에 붙인다.
    static func pace(_ id: String) -> CGFloat {
        switch (flight(id), stage(id)) {
        case (.eagle, "baby"): 22
        case (.eagle, "little"): 28
        case (.eagle, _): 30
        case (.gull, "baby"): 36
        case (.gull, "little"): 38
        case (.gull, _): 40
        case (.owl, _): 32
        default: 45
        }
    }
    // 무대(관리 창, 튜토리얼, 아이템 화면)에서 펫이 차지하는 높이에 곱하는 값. 새는 다른 친구만큼 키우면 작은 맛이 없어 작게 세운다.
    // 퍼덕일 때 편 날개도 옆으로 잘리지 않는다. 독수리는 작은 새가 아니라 날개가 들어갈 만큼만 줄인다. 도감과 상점의 작은 그림은 알아보기 쉽게 그대로 채운다.
    // 갈매기는 날개가 길어 활짝 펴면 키의 두 배가 넘는다. 바람을 탈 때 날개 끝까지 보이게 그만큼 작게 세운다. 올빼미도 날개가 커서 조금 줄인다.
    static func stageShare(_ id: String) -> CGFloat {
        switch flight(id) {
        case .sparrow: 0.74
        case .eagle: 0.9
        case .gull: 0.76
        case .owl: 0.86
        case nil: 1
        }
    }
    static func stage(_ id: String) -> String? { model(id)?.stage }
    // 도감과 상점을 보고 나면 풀어 둔 모델과 꼭짓점이 앱이 끝날 때까지 남아 수십 MB가 된다.
    // 관리 창을 닫으면 지금 펫의 모델(앉기, 걷기, 잠)과 알만 남기고 비운다. 이미 그려진 장면은 제 도형을 그대로 가지고 있다(출시 전 최적화, 2026-11-17).
    static func trimCaches(keeping base: String) {
        let keep: (String) -> Bool = { $0 == "egg" || $0 == base || $0.hasPrefix(base + "-") }
        decoded = decoded.filter { keep($0.key) }
        meshCache = meshCache.filter { keep($0.key) }
    }
    private static var headrooms: [String: CGFloat] = [:]

    // 기본 구도(바탕화면)의 카메라 배율. 클수록 펫이 작게 보인다.
    // 바닥은 어느 배율에서나 화면 아래에서 같은 비율(약 22%)에 놓이도록 카메라 높이를 배율에 비례시킨다.
    static func viewScale(_ id: String) -> CGFloat {
        if id == "egg" { return 15 }
        let stage = model(id)?.stage
        // 어른 독수리는 키가 크고 날개가 길다. 모자를 쓰고 날거나 들려서 날개를 치켜들 때 창 위로 잘리지 않게 카메라를 그만큼 물린다.
        if stage == "grown", flight(id) == .eagle { return 21.5 }
        let base: CGFloat = stage == "baby" || stage == "little" ? 18 : 19.5
        // 갈매기는 참새보다 크고 고양이보다 작게 보이고, 활짝 편 날개 끝이 창 밖으로 잘리지 않게 조금 물러난다.
        if flight(id) == .gull { return base * (stage == "baby" ? 1 : stage == "little" ? 1.12 : 1.06) }
        // 덩치 큰 유료 품종(메인쿤 등)은 같은 단계의 무료 고양이(치즈)보다 큰 만큼만 카메라를 물려 걷기와 들림에서 잘리지 않게 한다.
        // 앉은 키와 걷는 몸 길이(들림은 걷는 몸을 세로로 매단다) 중 더 많이 넘는 쪽을 따른다. 앉은 키는 2% 여유를 둔다. 도마뱀은 지금 구도를 그대로 쓴다(포유류만 맞춘다).
        // 걷기와 잠 모델도 앉은 모델 기준으로 재서 자세가 바뀔 때 크기가 튀지 않는다.
        guard let stage, stage != "egg", id.hasPrefix("cat-") || id.hasPrefix("dog-") else { return base }
        let mine = bulk(id), ref = bulk("cat-\(stage)-cheese")
        guard ref.top > 0, ref.length > 0 else { return base }
        return base * max(1, mine.top / (ref.top * 1.02), mine.length / (ref.length * 1.0))
    }

    private static var bulks: [String: (top: CGFloat, length: CGFloat)] = [:]
    private static func bulk(_ id: String) -> (top: CGFloat, length: CGFloat) {
        let base = Self.baseID(id)
        if let known = bulks[base] { return known }
        let top = CGFloat(model(base)?.cells.map { $0.p[1] + $0.s[1] / 2 }.max() ?? 0)
        let zs = model(base + "-walk")?.cells.map { CGFloat($0.p[2]) } ?? []
        let value = (top: top, length: (zs.max() ?? 0) - (zs.min() ?? 0))
        bulks[base] = value
        return value
    }
    static func viewHeight(_ id: String) -> CGFloat { id == "egg" ? 7 : viewScale(id) * 10 / 18 }

    // 기본 구도에서 화면 위쪽 끝과 펫 머리 사이의 여백을 화면 높이에 대한 비율로 돌려준다. 말풍선을 머리 가까이에 놓는 데 쓴다.
    static func headroom(modelID: String) -> CGFloat {
        if let known = headrooms[modelID] { return known }
        guard let model = model(modelID) else { return 0 }
        let hidden = Set(["crack", "crack2", "peek", "eyesClosed", "badge"]).union(wingParts)
        let cells = model.cells.filter { !hidden.contains($0.part) }
        let xs = cells.flatMap { [$0.p[0] - $0.s[0] / 2, $0.p[0] + $0.s[0] / 2] }
        let center = ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2
        var top = -Float.infinity
        for cell in cells {
            for dx in [-0.5, 0.5] as [Float] {
                for dz in [-0.5, 0.5] as [Float] {
                    let x = cell.p[0] + dx * cell.s[0] - center
                    let y = cell.p[1] + cell.s[1] / 2
                    let z = cell.p[2] + dz * cell.s[2]
                    // 장면과 같은 순서로 yaw를 돌린 뒤 앞으로 0.22 기울인다.
                    let depth = -x * sin(model.yaw) + z * cos(model.yaw)
                    top = max(top, y * cos(0.22) - depth * sin(0.22))
                }
            }
        }
        let scale = Float(viewScale(modelID))
        let cameraY = Float(viewHeight(modelID))
        let room = CGFloat(min(1, max(0, (cameraY + scale - top) / (2 * scale))))
        headrooms[modelID] = room
        return room
    }

    // 새가 떠오를 수 있는 높이(칸). 모자를 쓰면 모자 끝이 바탕화면 창 위로 잘리지 않을 만큼만 난다. 모자가 없으면 막지 않는다.
    static func ceiling(_ id: String, outfits: [PetWornOutfit]) -> CGFloat {
        let base = baseID(id)
        guard let model = model(base) else { return .infinity }
        let hat = outfits.compactMap { worn in PetOutfits.find(worn.item).map { PetOutfits.rise($0, base: model, size: worn.size) } }.max() ?? 0
        return hat > 0 ? max(1.5, headroom(modelID: base) * 2 * viewScale(base) - hat - 1.5) : .infinity
    }

    let scene = SCNScene()
    let camera = SCNNode()
    private let turn = SCNNode()
    // turn의 부모. 들렸을 때 머리 위를 축으로 흔들리는 움직임과 눌렸다 펴지는 움직임을 여기에 준다(프레임 구동).
    private let sway = SCNNode()
    // sway와 turn 사이. 관리 창에서 위아래로 끌어 돌린 각도를 화면 가로축으로만 준다(EOLLA-286).
    // 회전축은 몸 가운데라 거꾸로 돌려도 무대 밖으로 나가지 않는다. 돌리지 않을 때는 변환이 없다.
    private let tumble = SCNNode()
    // turn과 body 사이. 앉거나 자며 쉬는 몸의 숨쉬기, 웅크림, 기지개, 털 부풀리기, 폴짝을 프레임마다 여기에 준다(stepRest, EOLLA-304).
    // 전에는 몸(body)에 동작(SCNAction)으로 걸어 기분이 바뀔 때마다 숨이 처음부터 다시 시작했고(몸이 한 번에 1px쯤 줄어 숨이 끊겨 보였다),
    // 졸 때와 추울 때의 웅크림은 한 프레임에 줄었다 펴졌다. 기지개와 털 부풀리기는 숨쉬기와 같은 몸 크기를 서로 덮어써 0.45초 만에 4% 튀었다.
    // 원점이 바닥이라 발은 바닥에 붙은 채 커지고 줄어든다. 자세 모델을 바꿔도 이 노드는 그대로라 이어 주기(beginMorph)는 이 노드 좌표에서 잇는다.
    // 맥북은 turn에 붙어 있어 숨쉬기와 폴짝을 따라가지 않는다.
    private let bounce = SCNNode()
    // 옷을 갈아입으며 한 바퀴 도는 노드(change). 끌어 돌린 각도와 거울상을 주는 turn과 따로 둔다.
    private let whirl = SCNNode()
    private var body = SCNNode()
    private var parts: [String: SCNNode] = [:]
    // 재질은 장면마다 한 벌만 만들어 모든 자세 모델이 같이 쓴다. 색은 applyPaint가 칠한다.
    private let materials: [String: SCNMaterial] = Dictionary(uniqueKeysWithValues: PetTint.slots.map { slot in
        let material = SCNMaterial()
        material.lightingModel = .lambert
        return (slot, material)
    })
    private var basePositions: [String: SCNVector3] = [:]
    // 등 위 친구(숲 정원 거북의 새, 산호 정원 거북의 물고기)의 길과, 그 길을 따라간 시간.
    // 시간은 앉기, 걷기 모델을 오가도 이어지고(두 모델의 길이 같다), 장면이 멈춘 동안은 흐르지 않아 다시 움직일 때 튀지 않는다.
    private var buddyPlan: VoxelModel.Buddy?
    private var buddyClock: Double = 0
    // 지금 도는 길 번호(Buddy.loops). 앉기와 걷기 모델은 같은 길들을 가져 바뀌어도 이어 간다.
    private var buddyLoop = 0

    // 친구를 길 위의 지금 자리로 옮긴다. 매 프레임 부위 하나의 위치와 방향만 바꾸고 그리는 박자(refreshFrameRate)는 올리지 않는다.
    // 부위 노드의 원점은 축(pivot)이라, 친구의 중심(center)이 길의 점에 오도록 돌린 만큼 원점을 되돌려 놓는다.
    private func moveBuddy(_ dt: CGFloat) {
        guard let plan = buddyPlan, let node = parts["buddy"], let pivot = basePositions["buddy"], plan.center.count == 3 else { return }
        buddyClock += Double(dt)
        // 한 바퀴를 마치면 집(첫 점)에 와 있다. 다른 길 하나를 무작위로 골라 이어 간다(같은 길을 두 번 잇지 않는다).
        let count = plan.loops?.count ?? 1
        if buddyLoop >= count { buddyLoop = 0 }
        var length = Self.buddyLength(plan.loop(buddyLoop))
        while length > 0, buddyClock >= length {
            buddyClock -= length
            if count > 1 { buddyLoop = (buddyLoop + Int.random(in: 1..<count)) % count }
            length = Self.buddyLength(plan.loop(buddyLoop))
        }
        let (point, yaw) = Self.buddyPose(plan, loop: buddyLoop, at: buddyClock)
        let cx = plan.center[0] - Float(pivot.x), cy = plan.center[1] - Float(pivot.y), cz = plan.center[2] - Float(pivot.z)
        let co = cos(yaw), si = sin(yaw)
        node.position = SCNVector3(point.x - (cx * co + cz * si), point.y - cy, point.z - (-cx * si + cz * co))
        node.eulerAngles.y = CGFloat(yaw)
    }

    // 길 위에서 time초 뒤의 중심 자리와 방향. 점 i에서 i+1까지 path[i][4]초에 가며 위로 path[i][5]만큼 포물선을 그린다.
    // 새(hop)는 제자리에서 부드럽게 돌아서고(뛰는 동안은 방향이 같다), 물고기(swim)는 가는 내내 고르게 돈다. 생성기(scripts/models/buddy.mjs의 poseAt)와 같은 식이다.
    nonisolated static func buddyLength(_ path: [[Float]]) -> Double {
        path.filter { $0.count >= 6 }.reduce(0) { $0 + Double(max(0, $1[4])) }
    }

    nonisolated static func buddyPose(_ plan: VoxelModel.Buddy, loop: Int = 0, at time: Double) -> (position: SIMD3<Float>, yaw: Float) {
        let path = plan.loop(loop).filter { $0.count >= 6 }
        let total = buddyLength(path)
        guard let first = path.first, total > 0 else {
            return (SIMD3(plan.center[0], plan.center[1], plan.center[2]), 0)
        }
        var t = time.truncatingRemainder(dividingBy: total)
        if t < 0 { t += total }
        var i = 0
        while i < path.count - 1, t >= Double(path[i][4]) { t -= Double(path[i][4]); i += 1 }
        let a = path[i], b = i + 1 < path.count ? path[i + 1] : first
        let u = a[4] > 0 ? Float(min(1, max(0, t / Double(a[4])))) : 1
        let turn: Float = plan.kind == "hop" ? u * u * (3 - 2 * u) : u
        var d = b[3] - a[3]
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        let position = SIMD3(a[0] + (b[0] - a[0]) * u, a[1] + (b[1] - a[1]) * u + a[5] * sin(.pi * u), a[2] + (b[2] - a[2]) * u)
        return (position, a[3] + d * turn)
    }
    let effects = PetEffects()
    private var shownWeather: PetWeather?
    var frameRateLimit: Int?
    var displayOnly = false
    private var fitted: (model: String, aspect: CGFloat, fill: CGFloat)?
    // 지금 보이는 자세 모델. 매 프레임 묻는 성질(걷기, 잠, 헤엄, 꼬리 떨어짐)은 모델이 바뀔 때 한 번만 정해 둔다.
    // 전에는 tick마다 문자열 끝을 비교하고 모델 사전을 찾았다(120Hz에서 초당 수백 번).
    private var key = "" {
        didSet {
            // 들림 자세(-hold)도 걷기와 같은 부위(다리 넷)라 같이 다룬다.
            keyIsWalk = key.hasSuffix("-walk") || key.hasSuffix("-hold")
            keyIsSleep = key.hasSuffix("-sleep")
            let model = Self.model(key)
            // 물범(undulate)도 바다 종족이라 들림, 맥북 자리, 먹기는 바다거북과 같이 다룬다. 움직임(기어가기), 맥북 치는 손, 버릇은 따로 한다.
            // 하프물범(lie)은 배를 깔고 엎드린 물범이다. 기어가기는 같고, 앞지느러미는 바닥에 옆으로 펼쳐 둔다(앉은 물범의 모은 각도를 쓰지 않는다).
            keySwims = model?.gait == "swim" || model?.gait == "undulate" || model?.gait == "lie"
            keyUndulates = model?.gait == "undulate" || model?.gait == "lie"
            keyLies = model?.gait == "lie"
            // 새(hop, strut, swagger, toddle)는 네 발이 아니라 날개(접으면 armL, armR, 펴면 wing과 tip)와 두 다리(legBL, legBR)다. 달리는 대신 난다.
            // 참새(hop)는 걷는 대신 콩콩 뛰고 잠시도 가만있지 않으며 맥북은 부리로 쫀다. 독수리(strut)는 느긋하게 걷고 도도하게 굴며 맥북은 올라서서 발로 밟는다.
            // 올빼미(toddle)는 뒤뚱뒤뚱 걷고, 몸이 어떻게 기울어도 얼굴은 반듯하게 둔 채 고개를 크게 돌린다. 맥북은 부리로 한 자씩 누른다.
            // 갈매기(swagger)는 날고 먹고 버릇을 고르는 차례만 다른 새와 같이 쓰고, 몸의 자세는 모두 PetGull이 만든다(stepGull).
            let flight = Self.flight(key)
            keyFlies = flight != nil
            keyFlight = flight ?? .sparrow
            keyHops = flight == .sparrow
            keyStruts = flight == .eagle
            keySwaggers = flight == .gull
            keyToddles = flight == .owl
            // 바탕화면 창은 크기 1일 때 세로 180pt이고 정사영 배율은 화면 높이의 절반이다. 창과 펫의 크기는 같이 바뀌므로 펫 크기와 상관없다.
            keyPace = keyStruts || keyToddles ? Self.pace(key) * Self.viewScale(key) / 90 : 0
            keySheds = model?.sheds == true
        }
    }
    private var keyIsWalk = false
    private var keyIsSleep = false
    private var keySwims = false
    private var keyUndulates = false
    private var keyLies = false
    private var keyFlies = false
    private var keyFlight = PetFlight.Style.sparrow
    private var keyHops = false
    private var keyStruts = false
    private var keySwaggers = false
    private var keyToddles = false
    // 독수리와 올빼미가 바탕화면에서 걷는 빠르기(초당 칸, strut, toddle).
    private var keyPace: CGFloat = 0
    private var keySheds = false
    private var previousMood: PetMood?
    // 지금 하고 있는 품종 버릇 동작과 시작 시각. 버릇은 매 프레임(tick) 자세를 정하고, 끝나면 원래 자세로 돌아간다.
    private var quirk: String?
    private var quirkStart: CFTimeInterval = 0
    // 버릇 도중에 한 번씩 하는 일(음표 띄우기)을 몇 번 했는지.
    private var quirkBeat = 0
    private var previousReduced: Bool?
    private var previousEgg: EggPhase?
    private var palette = ""
    private var ground = SCNNode()
    // 음식, 맥북, 치장이 받는 그늘빛. 새가 고개를 숙일 때마다 맥북 뚜껑까지 밝아졌다 어두워지지 않게 펫의 그늘빛(ground)과 나눈다.
    private var propGround = SCNNode()
    private static let groundLight: CGFloat = 520
    // 그늘빛(ground)의 색과 배의 색(applyPaint). 새가 몸을 젖히면 그만큼(underglow) 그늘빛을 배 색으로 밝힌다(lightBelly).
    private var shade: (ground: NSColor, belly: NSColor) = (.black, .white)
    private var underglow: CGFloat = 0
    private var glow = SCNNode()
    // 부화 연출을 마치고 아기로 바뀌는 순간에만 등장 연출을 한 번 보여 준다.
    private var arriving = false
    private var paint: (color: String, rare: Bool) = (PetPalette.defaultID, false)
    // 도감에서 아직 만나지 못한 종을 그림자처럼 한 색으로 그린다.
    var silhouette = false
    // 먹이 연출. 진행 중인 먹이 번호와 음식 노드, 걸어간 거리(장면 단위)를 둔다.
    private var mealID: Int?
    private var mealTask: Task<Void, Never>?
    // 먹이를 향해 걷는 동안. 이때의 걸음은 돌아다닐 때와 같이 프레임 구동(tick)이 그린다.
    private var mealWalking = false
    // 바탕화면에서 먹이까지 걷는 동안 창을 따라 옮긴다(EOLLA-288). 전에는 펫이 창 안에서 걸어가고 끝날 때 창을 한 번에 옮겼는데,
    // 창 이동과 장면이 같은 화면 갱신에 들어가지 않으면 앉는 순간 한 프레임 옆으로 튀어 깜빡였다.
    // distance는 장면 단위, foodX는 먹이 장면에서 창을 옮기기 전 자리 기준 음식의 장면 x다. 음식은 창이 옮겨진 만큼 반대로 옮겨 바탕화면에 그대로 둔다.
    private var mealWalk: (start: CFTimeInterval, duration: Double, distance: CGFloat, foodX: CGFloat)?
    // 음식이 창 안에 다 들어가지 않을 만큼 멀면, 떨어뜨리기 전에 창을 먹이 쪽으로 먼저 옮겨 둔다(EOLLA-307). distance는 장면 단위이고 방향을 포함한다.
    // 펫은 창이 옮겨진 만큼 장면 안에서 반대로 옮겨 바탕화면에 그대로 둔다. 걷기 시작하면 먼저 옮긴 만큼은 창 안에서 걷고, 그 뒤로는 창이 따라간다.
    private var mealLead: (start: CFTimeInterval, duration: Double, distance: CGFloat, foodX: CGFloat)?
    // 바탕화면에서 음식이 떨어지는 거리(장면 단위, 펫 앞 끝에서 걸어갈 만큼). 전에는 어른이 창 끝에 막혀 3칸에서 6칸(어른 개와 바다거북은 3칸 남짓)만 걸어
    // 음식이 가깝고 덜 걷는다는 의견이었다(EOLLA-307). 9칸은 너무 멀다는 의견으로 모두 아기와 같은 6칸을 걷게 했다(EOLLA-308).
    private static let mealDistance: CGFloat = 6
    // 먹이 쪽으로 돌아서는 동안의 목표 각도. 프레임 구동이 거울상을 바꾸기 전에 앉은 꼬리를 넘기는 데 쓴다.
    private var mealFacing: CGFloat?
    // 먹이 쪽으로 고개를 돌리기 시작한 시각, 처음 고개 각도와 돌릴 옆 각도(모두 화면에서 보이는 값). 프레임 구동이 거울상에 맞춰 넣는다.
    // 고개의 옆 돌림과 갸웃은 거울상에서 반대로 보여, 동작(rotateTo)으로 돌리면 정면을 지나는 순간 고개가 0.7라디안 튀었고
    // 왼쪽 먹이를 먹을 때는 고개가 먹이 반대쪽을 봤다(2026-12-09 측정).
    private var mealGlance: (at: CFTimeInterval, from: SCNVector3, to: CGFloat)?
    private var food: SCNNode?
    // 바탕화면처럼 창이 따라 움직이는 곳에서만 먹이를 향해 걸어간다. 관리 창과 메뉴 막대에서는 제자리에서 먹는다.
    var roams = false
    // 먹이 연출이 끝나거나 취소될 때 부른다. 걸어간 거리(장면 단위, 오른쪽이 +)를 넘겨 바탕화면 창이 그만큼 따라 옮긴다.
    var onMealEnd: ((Int, CGFloat) -> Void)?
    // 맥북 보기(PetWork). 꺼내 둔 맥북, 그때의 모델, 놓은 쪽(1이면 오른쪽), 지금 모습, 코드 줄을 바꿀 시각.
    private var laptop: PetLaptop?
    private var laptopBody = ""
    private var workSide: CGFloat = 1
    // 바뀌면 그리는 장 수를 다시 정한다. 타자 치는 동안은 크게 움직일 때처럼 그린다(refreshFrameRate, EOLLA-250).
    private var liveWork: PetWork? { didSet { if oldValue != liveWork { refreshFrameRate() } } }
    private var previousWork: PetWork?
    private var nextScribble: CFTimeInterval = 0
    // 쓰다듬기. 받는 동안 눈을 감고 기대며 하트가 떠오른다.
    private var livePetting = false
    private var nextHeart: CFTimeInterval = 0
    // 배고프거나 목마를 때 떠올리는 음식(PetStore.craving)과 지금 생각 풍선에 담긴 음식.
    // 풍선은 5초쯤 떠 있다가 사라지고 14에서 22초 뒤에 다시 뜬다. 둘 다 원하면 번갈아 보여 준다.
    private var craving: [String] = []
    private var shownThought: String?
    private var thoughtUntil: CFTimeInterval = 0
    private var nextThought: CFTimeInterval = 0
    private var thoughtTurn = 0
    private var thoughtSize: CGFloat = 1
    // 풍선 자리는 몸 둘레를 재야 해서(부위마다 꼭짓점 여덟 개) 초당 10번만 다시 잰다. 그 사이에는 잰 자리로 미끄러지듯 따라간다.
    private var thoughtTarget: (x: CGFloat, mirrored: Bool)?
    private var thoughtX: CGFloat = 0
    private var nextThoughtSpot: CFTimeInterval = 0
    // 튜토리얼처럼 생각 풍선을 보여 주는 게 목적인 장면. 곧바로 띄우고 2.2초마다 쉬지 않고 음식을 번갈아 바꾼다.
    var briskThoughts = false
    // 시무룩: 배고프거나 목마를 때(포만감이나 수분 20% 이하). 생각 풍선과 함께 보인다(2026-11-17 사용자 결정). 성장에는 영향이 없고 모습만 바뀐다(docs/feature-feeding.md).
    // 눈꼬리가 처진 눈꺼풀(eyesDroop), 떨군 고개와 한숨, 느릿느릿한 걸음. 먹으면 게이지가 차면서 바로 돌아온다.
    private var sulky: Bool { !craving.isEmpty && key != "egg" && !key.hasSuffix("-sleep") }

    init() {
        scene.background.contents = NSColor.clear
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 17
        // 바닥 그림자를 펫 뒤쪽 멀리 두므로 먼 곳까지 그린다.
        camera.camera?.zFar = 200
        camera.position = SCNVector3(0, 10, 80)
        scene.rootNode.addChildNode(camera)
        // 원본 시안의 조명: 위에서 오는 흰 하늘빛, 앞 위에서 비추는 주광, 왼쪽의 채움 빛, 아래에서 받는 그늘빛.
        // 그늘빛은 회색 대신 몸과 같은 색상의 진한 톤이다(update에서 칠한다). 그늘이 회색이면 칙칙해 보인다.
        // 주변광을 조금 줄여 윗면, 앞면, 옆면의 밝기 차를 키운다. 면이 한 덩어리로 뭉쳐 납작해 보였다(2026-11-22, 디자인 점검).
        addLight(.ambient, intensity: 190)
        addLight(.directional, intensity: 1380, from: SCNVector3(0.35, 1, 0.8))
        addLight(.directional, intensity: 480, from: SCNVector3(-0.8, 0.3, 0.6))
        ground = addLight(.directional, intensity: Self.groundLight, from: SCNVector3(0, -1, 0.3))
        ground.light?.categoryBitMask = PetEffects.petMask
        propGround = addLight(.directional, intensity: Self.groundLight, from: SCNVector3(0, -1, 0.3))
        propGround.light?.categoryBitMask = PetEffects.foodMask
        // 부화처럼 몸이 잠깐 환해지는 순간에 쓴다. 평소에는 꺼져 있다.
        glow = addLight(.ambient, intensity: 0)
        glow.light?.color = Self.glowColor
        turn.eulerAngles.x = 0.22
        whirl.addChildNode(bounce)
        turn.addChildNode(whirl)
        tumble.addChildNode(turn)
        sway.addChildNode(tumble)
        scene.rootNode.addChildNode(sway)
        scene.rootNode.addChildNode(effects.root)
    }

    @discardableResult
    private func addLight(_ type: SCNLight.LightType, intensity: CGFloat, from direction: SCNVector3? = nil) -> SCNNode {
        let node = SCNNode()
        node.light = SCNLight()
        node.light?.type = type
        node.light?.intensity = intensity
        node.light?.color = NSColor.white
        // 효과(반짝임)는 조명 없이 제 색으로 그리므로 펫과 먹이만 비춘다.
        node.light?.categoryBitMask = PetEffects.petMask | PetEffects.foodMask
        if let direction {
            node.position = direction
            node.look(at: SCNVector3Zero)
        }
        scene.rootNode.addChildNode(node)
        return node
    }

    // MARK: 프레임 구동
    // 정해진 동작을 차례로 트는 대신 매 프레임 자세를 계산하는 움직임(JAVADDA 펫의 방식을 옮김).
    // 1. 방향: 바로 돌지 않고 천천히 돌아선다.
    // 2. 쉬기: 고개와 꼬리가 멈추지 않고 살랑인다. 가끔 반대쪽이나 정면을 두리번거린다(늘 한쪽만 보지 않게).
    //    커서 쪽을 쳐다보는 동작은 고개만 돌린 것도, 몸 전체로 돈 것도 어색해서 뺐다(사용자 의견).
    // 3. 걷기와 달리기: 대각선 발을 번갈아 내딛고, 다리를 옆으로 벌린 채 걸음마다 몸과 꼬리를 좌우로 흔든다. 달릴 때는 발이 빨라지고 뒤로 흔적이 날린다.
    // 4. 들림: 네 발 모델을 세워 목덜미를 잡힌 것처럼 매달린다. 네 발을 버둥거리고 눈은 뜬 채 깜빡인다. 좌우로 흔들리지는 않는다.
    //    짧은 시간에 여러 번 아주 세게 흔들어야 꼬리가 떨어지고 1분 뒤 다시 자란다. 네 발 모델이 없는 알은 살짝 들리기만 한다.
    // 5. 자세 모델이 바뀌는 순간(앉기, 걷기, 잠)과 놓은 직후 살짝 눌렸다 펴진다.
    // 6. 바닥 그림자: 바탕화면 펫 아래에 가장자리가 흐린 그림자를 깐다. 높이 뜰수록 작고 옅어진다.
    // 움직임 줄이기에서는 돌지 않는다. 먹이 연출 중에는 그 연출이 자세를 정하므로 쉰다.
    weak var view: SCNView?
    // 지금 펫의 다음 단계 모델 이름(PetRecord.nextModelID). 바탕화면 장면이 미리 풀어 둔다. 다 자랐으면 nil이다.
    var upcoming: String?
    private var driver: Timer?
    // 화면이 그려지는 박자에 맞춰 tick을 부른다. 타이머로 돌리면 그리는 박자와 어긋나 움직임이 끊겨 보였다.
    private var link: CADisplayLink?
    private let linkTarget = FrameLink()
    private var liveMood: PetMood = .idle
    private var walkSide: CGFloat = 1
    private var running = false
    private var modelYaw: CGFloat = 0
    // 걸을 때 몸이 향하는 각도(모델의 걷기 각도). 위아래로 오르내리는 걸음은 어색하다는 사용자 의견으로 뺐다(2026-11-19). 펫은 옆으로만 걷는다.
    private func walkYaw(_ extra: CGFloat = 0) -> CGFloat {
        if let heading { return heading * (modelYaw + Self.walkYawExtra) }
        return walkSide * (modelYaw + Self.walkYawExtra + extra)
    }
    // 걷거나 달리는 방향을 부르는 쪽이 정한다. 1은 오른쪽 옆으로, 0은 화면 쪽으로, -1은 왼쪽 옆으로 달린다(사이 값은 그 사이 방향). 새는 달리는 대신 날아온다.
    // nil이면 바탕화면처럼 walking의 부호대로 옆으로 걷는다. 보물상자에서 화면 쪽으로 달려올 때 쓴다(EOLLA-295).
    var heading: CGFloat?
    // 걸을 때의 앞 기울기와 더 옆으로 돌리는 각도. 시안 비교 때 그림 도구가 바꿔 본다.
    static var walkTilt: CGFloat = 0.12
    static var walkYawExtra: CGFloat = 0
    // 모델의 앞뒤 끝과 폭(장면 단위). 세워서 매달 때의 높이와 그림자 크기를 정한다.
    private var modelBack: CGFloat = 0
    private var modelFront: CGFloat = 0
    private var shadowHalf: CGFloat = 6
    private var modelRump: (back: CGFloat, half: CGFloat) = (6, 4)
    // 몸을 세우면 머리만 다시 앞을 보게 돌린다. 그때 머리가 몸통에서 떨어지지 않도록 머리를 옮길 거리(몸 기준 위아래, 앞뒤).
    private var neck = SCNVector3Zero
    private static let stand: CGFloat = -1.5
    private static let headTurn: CGFloat = 1.38
    private var yaw: CGFloat = 0
    // 앉은 채 돌아볼 때의 도는 빠르기(초당 라디안), 돈 각도, 들썩이는 세기(0에서 1)와 높이(stepTurn).
    private var yawSpeed: CGFloat = 0
    private var shuffled: CGFloat = 0
    private var shuffling: CGFloat = 0
    private var shuffle: CGFloat = 0
    private var hasYaw = false
    // 바탕화면에서 바라보는 쪽. 1이면 오른쪽, -1이면 왼쪽이다. 관리 창과 메뉴 막대에서는 1이다.
    // 놓인 자리에 따라 화면 가운데 쪽을 본다. 화면 왼쪽에 놓이면 오른쪽을, 오른쪽에 놓이면 왼쪽을 본다.
    // 가운데 근처에서는 값이 0에 가까워 정면에 가깝게 앉는다(화면 너비의 4분의 1만큼 벗어나면 완전히 옆을 본다).
    private var facing: CGFloat = 1
    private var facingKnown = false
    private var gait: CGFloat = 0
    private var stride: CGFloat = 0
    private var lift: CGFloat = 0
    // 걷는 동안 창 자리의 소수 부분만큼 펫을 옆으로 옮기는 거리(장면 단위, EOLLA-206).
    private var walkNudge: CGFloat = 0
    // 몸을 세운 정도(0에서 1)와 그때 들어 올린 높이
    private var rise: CGFloat = 0
    private var raise: CGFloat = 0
    private var wasHeld = false
    private var releasedAt: CFTimeInterval = -10
    // 놓은 뒤 떨어지는 몸. 놓은 시각, 그때 몸을 세운 정도, 몸을 다 눕히는 데 걸리는 시간, 그때 앞으로 숙인 기울기, 바닥 높이(sway 바깥 좌표),
    // 놓을 때 발이 바닥보다 내려가 있던 만큼(음수), 놓을 때 무게 중심의 높이, 떨어지는 빠르기(장면 단위/초, 아래가 음수), 발을 바닥에 딛고 넘어가는 중인지,
    // 다 눕혀 앉은 모델로 이었는지, 앉은 모델의 바닥으로 바꿨는지, 앞 프레임에 바닥이 받쳐 준 높이(바닥에 부딪는 빠르기를 측정한다), 바닥에 부딪쳐 눌렸는지.
    private struct Drop {
        let at: CFTimeInterval
        let rise: CGFloat
        let turnover: CGFloat
        let tilt: CGFloat
        var floor: CGFloat?
        var sink: CGFloat?
        var center: CGFloat?
        var velocity: CGFloat = 0
        var planted = false
        var turnedOver = false
        var seated = false
        var support: CGFloat?
        var landed = false
        func turned(_ now: CFTimeInterval) -> Bool { now - at >= Double(turnover) }
    }
    private var drop: Drop?
    // 떨어지는 빠르기가 1초에 붙는 양(장면 단위/초). 들어 올린 높이(6에서 12칸)만큼 떨어지는 데 0.23에서 0.33초 걸린다.
    private static let gravity: CGFloat = 220
    // 떨어지는 동안 미뤄 둔 모델 바꾸기. 놓을 때 앉은 모델로 바로 바꾸지 않고 들린 모델로 몸을 눕히며 떨어진 뒤,
    // 다 눕히면 이 갱신을 불러 앉은 모델로 잇는다.
    private var landingUpdate: (() -> Void)?
    // 바닥에 닿아 눌렸다 펴지기 시작한 시각과 눌리는 정도.
    private var touchdown: (at: CFTimeInterval, depth: CGFloat)?
    private var poseAt: CFTimeInterval = -10
    // 들린 시각과 버둥거림 박자. 처음 1초는 버둥대다가 차츰 늘어지고, 세게 흔들면 다시 버둥댄다(2026-11-22 사용자 결정).
    private var heldAt: CFTimeInterval = 0
    private var flail: CGFloat = 0
    // 쉴 때 멈춰 두는 갸웃 각도. 시선을 바꿀 때마다 새로 정한다(setLook).
    private var headTilt: CGFloat = 0
    // 꼬리 끝을 톡 치는 때. 쉴 때는 꼬리를 가만히 두고 가끔만 친다.
    private var tailFlickAt: CFTimeInterval = 0
    // 자는 동안 뒤척이는 때.
    private var twitchAt: CFTimeInterval = 0
    private var lastTick = CACurrentMediaTime()
    private var lastWindowX: CGFloat?
    // 장면마다 시작 시각을 두어 움직임의 박자가 겹치지 않는다.
    private let started = CACurrentMediaTime()
    private var shadow: SCNNode?
    private var nextTrail: CFTimeInterval = 0
    // 꼬리 떨어지기. 도마뱀만 떨어진다(모델의 sheds). 한 번 떨어지면 모든 화면의 펫이 꼬리 없이 보이도록 함께 쓴다. 앱을 다시 켜면 돌아온다.
    // 꼬리가 떨어진 사이에 다른 종족 친구로 바꾸면 그 친구의 꼬리는 그대로 보인다.
    private static var tailGoneAt: CFTimeInterval?
    private static let tailRegrow: CFTimeInterval = 60
    // 이 장면의 꼬리가 자란 크기(1이면 다 자랐다). 다시 자라는 중이면 작다(applyTail).
    private var tailSize: CGFloat = 1
    private var shakes: [CFTimeInterval] = []
    private var shedsTail: Bool { keySheds }
    // 디버그 패널에서 꼬리를 떨어뜨리거나 바로 다시 자라게 한다.
    private static var dropRequested = false
    static var tailIsGone: Bool { tailGoneAt != nil }
    // 이 모델의 종족이 꼬리가 떨어지는지(디버그 패널의 버튼을 켜고 끌 때 쓴다).
    static func shedsTail(_ modelID: String) -> Bool { model(modelID)?.sheds == true }
    #if DEBUG
    static var debugFacing: CGFloat?
    #endif
    static func debugDropTail() {
        guard tailGoneAt == nil else { return }
        dropRequested = true
        // 바탕화면 펫이 떨어지는 모습을 그린다. 펫이 숨겨져 있거나 움직임 줄이기면 그냥 없앤다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            if dropRequested {
                dropRequested = false
                tailGoneAt = CACurrentMediaTime()
            }
        }
    }
    static func debugRegrowTail() {
        if tailGoneAt != nil { tailGoneAt = CACurrentMediaTime() - tailRegrow }
    }
    private var lastShake: CGFloat = 0

    private var driving: Bool { driver != nil || link != nil }
    private static let legs = ["legFL", "legFR", "legBL", "legBR"]
    // 하루 종일 켜 두는 앱이라 가만히 있을 때는 적게 그린다(출시 전 최적화, 2026-11-17).
    // 푹 자거나 조는 동안은 느린 숨쉬기뿐이라 초당 15장, 앉아서 쉬거나 일할 때는 30장이다.
    // 들기, 놓기, 걷기, 먹기, 인사, 쓰다듬기, 버릇처럼 크게 움직일 때만 화면이 낼 수 있는 최대(120Hz 화면이면 120장)로 그린다.
    private var frameRate = 30
    private var liveWalking = 0
    // 첫 만남(온보딩) 알: 포인터 쪽으로 몸을 기울이고(lean, 가로와 세로 -1에서 1), 누르면 콩닥 두 번 뛴다(heartbeat).
    var lean = CGPoint.zero { didSet { if (lean == .zero) != (oldValue == .zero) { refreshFrameRate() } } }
    private var leanNow = CGPoint.zero
    private var heartAt: CFTimeInterval = -9
    // 관리 창 무대에서 펫을 끌어 돌려 본 각도(EOLLA-281). 좌우(spin)는 펫이 스스로 정한 방향(yaw)에 더하고,
    // 위아래(tilt)는 tumble 노드로 화면 가로축을 따라 한 바퀴 돌린다(EOLLA-286).
    // 도는 동안은 거울상을 바꾸지 않는다. 옆과 뒤에서도 머리와 몸이 붙어 보여(여러 각도로 그려 확인, 2026-12-05) 한 바퀴를 다 돌린다.
    // 놓으면 끈 속도로 조금 더 돌다가 멈추고, 5초 뒤 가까운 쪽으로 원래 방향에 돌아온다(사용자 요청, 2026-12-05). 먹는 중에는 돌지 않는다.
    // 끈 각도는 목표(spinGoal, tiltGoal)로만 두고, 보이는 각도(spin, tilt)는 프레임마다 임계 감쇠 스프링으로 따라간다(EOLLA-291).
    // 전에는 마우스 이벤트가 올 때마다 각도를 바로 넣어, 이벤트 박자와 화면 박자가 어긋나 툭툭 끊겨 보였다.
    // 따라가는 시간은 끄는 동안과 관성 때 짧게(spinFollow), 원래 방향으로 돌아올 때 길게(spinReturn) 둬서 천천히 출발해 천천히 멈춘다.
    private var spin: CGFloat = 0
    private var spinGoal: CGFloat = 0
    private var spinVelocity: CGFloat = 0
    private var spinSpeed: CGFloat = 0
    private var tilt: CGFloat = 0
    private var tiltGoal: CGFloat = 0
    private var tiltVelocity: CGFloat = 0
    private var tiltSpeed: CGFloat = 0
    private static let spinReturnDelay: CFTimeInterval = 5
    private static let spinFollow: CGFloat = 0.07
    private static let spinReturn: CGFloat = 0.5
    private var spinning = false
    private var spinReturning = false
    private var spinTouchedAt: CFTimeInterval = 0
    private var spinLively = false { didSet { if spinLively != oldValue { refreshFrameRate() } } }
    // 끄는 동안과 관성으로 도는 동안은 화면이 낼 수 있는 최대로 그린다(ProMotion이면 120장). 들고 끌 때와 같다.
    private var spinFast = false { didSet { if spinFast != oldValue { refreshFrameRate() } } }
    var heartbeats = 0
    var greets = 0
    func heartbeat() { heartAt = CACurrentMediaTime(); boost(0.6) }

    // 4초 안에 다시 눌렀을 때의 작은 반응(PetStore.greetLevel). 첫 번째의 폴짝과 버릇은 기분(.happy) 동작이 한다.
    // 1은 고개만 갸웃, 2는 눈을 천천히 깜빡이며 몸을 살짝 돌린다. 매번 똑같이 폴짝 뛰면 기계처럼 보였다(2026-11-22 사용자 결정).
    func greeted(level: Int) {
        guard level > 0, key != "egg", !keyIsWalk, !keyIsSleep, mealID == nil, liveMood != .held, parts["head"] != nil else { return }
        boost(1.4)
        // 올빼미의 버릇은 고개를 크게 돌려 두므로, 누르면 그것부터 거두고 반응한다.
        if keyToddles, quirk != nil, quirkCut == nil { quirkCut = CACurrentMediaTime() }
        if level == 1, gull != nil {
            // 갈매기는 부리를 위로 톡톡 두 번 치켜들어 인사한다.
            playQuirk("toss")
        } else if keyStruts {
            // 독수리는 갸웃하지 않는다. 두 번째에는 왜 또 부르냐는 듯 곁눈질하고, 자꾸 누르면 흥 하고 외면한다. 맥북 앞에서는 곁눈질만 한다.
            if level == 1 || liveWork != nil {
                // 눈을 감고 외면하던 중이면 거두고 본다. 펼친 날개(unfurl)는 그대로 둔 채 고개만 돌린다.
                if let quirk, quirk != "unfurl", quirkCut == nil { quirkCut = CACurrentMediaTime() }
                // 맥북 앞에서는 누를 때마다 다시 본다. 보던 중이면 돌린 고개에서 이어 간다.
                let now = CACurrentMediaTime()
                nodAt = now - 0.3 * Self.smoothed(nodReach(now))
            } else {
                // 곁눈질하던 중이면 그만큼에서 바로 거두며 외면한다.
                let now = CACurrentMediaTime()
                nodAt = now - 1 - 0.4 * Self.smoothed(1 - nodReach(now))
                playQuirk("hmph")
            }
        } else if level == 1 {
            nodAt = CACurrentMediaTime()
        } else {
            shutUntil = CACurrentMediaTime() + 0.3
            setLook(displayOnly ? .front : .other, until: CACurrentMediaTime() + 1.6)
            if keyToddles, !aloft { shuffleAt = CACurrentMediaTime() }
        }
    }
    // 두 번째로 눌렀을 때(nodAt)의 세기(0에서 1). 갸웃은 0.25초에 기울이고 0.6초 머문 뒤 0.3초에 돌아온다. 독수리의 곁눈질은 0.3초에 돌리고 0.7초 바라본 뒤 0.4초에 거둔다.
    // 올빼미는 더 크게 갸웃하므로 따로 걸러 눕힌다(nodLean).
    private func nodReach(_ now: CFTimeInterval) -> CGFloat {
        let x = CGFloat(now - nodAt)
        return keyStruts ? Self.envelope(x, rise: 0.3, hold: 0.7, fall: 0.4) : Self.envelope(x, rise: 0.25, hold: 0.6, fall: 0.3)
    }
    // smoothstep 값이 y가 되는 때(0에서 1). 하던 세기에서 이어 가는 데 쓴다.
    private static func smoothed(_ y: CGFloat) -> Double { 0.5 - sin(asin(1 - 2 * Double(min(1, max(0, y)))) / 3) }
    private static func beat(_ x: Double) -> CGFloat {
        if x < 0 { return 0 }
        if x < 0.16 { return CGFloat(sin(.pi * x / 0.16)) }
        if x > 0.22, x < 0.38 { return CGFloat(sin(.pi * (x - 0.22) / 0.16) * 0.7) }
        return 0
    }
    // 놓은 직후 착지, 펫 바꾸기, 축하 반짝임, 콩닥처럼 짧게 크게 움직이는 순간은 1초 동안 최대로 그린다.
    private var boostUntil: CFTimeInterval = 0
    // 쉬는 몸의 움직임(stepRest, bounce 노드). 숨의 박자(breathPhase)는 기분이 바뀌어도 끊기지 않고 이어지며,
    // 숨의 깊이와 빠르기, 웅크림(crouch)은 목표로 천천히 옮겨 간다.
    private var breathPhase: CGFloat = 0
    private var breathDepth: CGFloat = 0
    private var breathPace: CGFloat = 1.8
    private var crouch: CGFloat = 1
    // 먹이 연출에서 졸거나 자다가 받으면 깨기 전까지 웅크린 채 둔다(startMeal).
    private var mealCrouch = false
    // 기지개를 시작한 시각과 다른 일(걷기, 들림, 쓰다듬기, 맥북)로 끊긴 시각. 끊기면 0.25초에 걸쳐 빠진다.
    private var stretchAt: CFTimeInterval?
    private var stretchCut: CFTimeInterval?
    // 폴짝. 기뻐할 때(big)는 웅크렸다 뛰어 착지에서 눌리고, 눈 올 때는 작게 뛴다. 눈 오는 날 다음에 뛸 때들(snowHops).
    private var hopAt: CFTimeInterval = -10
    private var hopBig = true
    private var snowHops: [CFTimeInterval] = []
    // 기뻐할 때 고개를 갸웃했다 돌아오는 것의 시작 시각(sitPose).
    private var happyAt: CFTimeInterval = -10
    // 연달아 두 번째로 눌러 고개를 갸웃한 것(greeted)과 하품(playMoment)의 시작 시각. 둘 다 sitPose가 고개에 섞는다.
    // 전에는 고개에 동작으로 걸어, 도는 동안 버릇이 바뀐 만큼이 동작이 끝나는 프레임에 한꺼번에 나타나 고개가 4도에서 12도 튀었다(EOLLA-360).
    private var nodAt: CFTimeInterval = -10
    private var yawnAt: CFTimeInterval = -10
    // 눈꺼풀(stepLids). 다음에 깜빡일 때, 잠깐 감아 두는 끝(시선 옮기기, 세 번째 누르기, 깜빡임), 품종 버릇과 먹이 연출이 감기는지.
    private var blinkAt: CFTimeInterval = 0
    private var shutUntil: CFTimeInterval = 0
    private var habitShut = false
    private var mealShut = false
    // 목도리도마뱀의 목도리를 펼친 정도(0에서 1). 기뻐할 때 0.2초에 펼쳐 1초까지 두었다가 0.4초에 접는다(stepFrill).
    private var frillRamp: CGFloat = 0
    // 쓰다듬는 자세의 세기(0에서 1). 받기 시작하면 0.25초, 끝나면 0.35초에 걸쳐 바뀐다(sitPose).
    private var petRamp: CGFloat = 0
    // 품종 버릇이 다른 일(쓰다듬기, 맥북, 졸기)로 끊긴 시각. 그때부터 0.25초에 걸쳐 빠진다(quirkOffsets).
    private var quirkCut: CFTimeInterval?
    // 앉은 몸의 바탕 자세(sitPose). 고개와 팔은 이 값을 목표로 천천히 옮기고, 버릇과 기지개는 그 위에 더한다.
    // 모델을 다시 만들면(poseBody가 바뀌면) 새 부위의 지금 각도에서 다시 시작한다.
    private var headRest = SCNVector3Zero
    private var armRest = (left: SCNVector3Zero, right: SCNVector3Zero)
    private weak var poseBody: SCNNode?
    // 지난 프레임에 sitPose가 앉은 자세를 맞췄는지. 아니면 다음에 맞출 때 부위의 지금 각도에서 다시 시작한다.
    private var sitPosing = false
    // sitPose가 마지막으로 쓴 몸 기울기와 높이. 바뀔 때만 써서, 추위 떨림처럼 몸에 거는 동작을 매 프레임 0으로 덮지 않는다.
    private var tiltWritten = SCNVector3Zero
    private var liftWritten: CGFloat = 0
    // 털 부풀리기(버릇 puff)의 지금 크기. 먹이나 걷기로 버릇이 갑자기 끝나도 0.08초에 걸쳐 돌아온다.
    private var puffed: CGFloat = 1
    // 축 늘어지거나(버릇 flop) 날기 전후로 웅크린(올빼미, poseAir) 몸이 눌려 퍼진 정도. habitSag가 목표이고 puffed처럼 이어 옮긴다.
    private var sagged: CGFloat = 0
    private var habitSag: CGFloat = 0
    // 올빼미가 놀라 홀쭉해진(버릇 slim) 정도. habitSlim이 목표이고 sagged처럼 이어 옮긴다.
    private var slimmed: CGFloat = 0
    private var habitSlim: CGFloat = 0
    // 지금 그린 그림자 반너비(placeShadow). 0이면 아직 그리지 않았다.
    private var shadowShown: CGFloat = 0
    // 들고 있어 그림자를 옅게 한 정도(0에서 1). 들고 놓는 프레임에 그림자가 툭 바뀌지 않게 옮긴다.
    private var shadowFaint: CGFloat = 0
    // 시선이 정한 고개의 바탕 자세. 쓰다듬는 동안은 시선을 고르지 않으므로 그 전 값을 둔다.
    private var gazeRest = SCNVector3Zero
    // 앉은 자세에 더하는 버릇, 갸웃, 쓰다듬기의 쪽(1 그대로, -1 좌우를 바꿈). 하는 도중에 거울상이 바뀌면 뒤집어, 화면에서는 하던 쪽으로 이어진다(turnOver).
    private var poseSide: CGFloat = 1
    // 바탕 자세 위에 더한 고개 각도(버릇, 기뻐서 갸웃). 고개에 동작이 걸린 동안 바탕 자세를 되찾는 데 쓴다.
    private var headExtra = SCNVector3Zero
    // 맥북 치는 꼬리 흔들림과, 새가 자판을 치려고 몸을 앞으로 숙인 각도와 참새가 빨리 쪼며 날개를 편 정도(0에서 1). 치기와 생각을 오갈 때 튀지 않게 옮긴다.
    private var workTail: CGFloat = 0
    private var workLean: CGFloat = 0
    private var workWings: CGFloat = 0
    // 하품, 기지개 같은 쉬는 동작과 추울 때 떨림의 다음 때. animate가 동작을 지워도 이어서 센다(idleMoments, scheduleShiver).
    private var momentAt: CFTimeInterval = 0
    private var momentStep = 0
    // 새가 바로 앞에 한 짓(birdMoment).
    private var lastMoment = ""
    // 독수리가 제자리에서 돌아서며 두 발을 번갈아 떼는 정도와 박자(sitPose).
    private var waddle: CGFloat = 0
    private var waddlePhase: CGFloat = 0
    // 독수리가 맥북에 올라서서 발로 자판을 밟는 동작(stepTread)과 그동안 고개가 향한 곳.
    private var tread = PetTread()
    private var treadGaze = SCNVector3Zero
    // 숨을 돌리는 동안 보는 사람을 곁눈질하는지. 쉴 때마다 새로 정한다.
    private var treadGlance = false
    private var shiverAt: CFTimeInterval = 0
    private var bigShiverAt: CFTimeInterval = -1000
    private var wokeAt: CFTimeInterval = -10
    private var growing = false
    // 자거나 졸다가 먹이를 받았을 때의 기분. 먹이 연출 앞에 깨어나는 순간을 넣는다(startMeal, Windows PetScene.mealWake와 같다).
    private var mealWake: PetMood?
    // 맥북 앞 자세(workPose)의 고개, 앞발, 몸이 통통 튀는 높이. 치기, 빨리, 생각이 바뀌거나 맥북을 막 꺼내면
    // 그때 보이던 자세(workOut)에서 짧게 섞어 옮긴다(workSwitch). 쓰다듬는 자세를 섞은 뒤에 잇는다.
    private typealias WorkAngles = (head: SCNVector3, armL: SCNVector3, armR: SCNVector3, lift: CGFloat)
    private var workShown: PetWork?
    private var workOut: WorkAngles = (SCNVector3Zero, SCNVector3Zero, SCNVector3Zero, 0)
    private var workSwitch: (from: WorkAngles, at: CFTimeInterval, length: CGFloat)?
    // 맥북 쪽으로 돌아앉는 중이라 거울상이 아직 반대쪽이면 참이다. 그동안은 자세를 좌우로 바꿔 넣어, 화면에는 처음부터 다 돌아앉았을 때의 쪽으로 보인다.
    private var workAway = false
    // 지난 프레임에 맥북 앞 자세를 맞췄는지. 아니면 다음에 맞출 때 지금 자세에서 섞기 시작한다.
    private var workPosing = false
    // 바탕화면 걸음의 빠르기 비율(DesktopPetController.stridePace). 다른 곳에서는 1이다. 0이면 새가 뛰다 말고 멈춰 두리번거린다.
    private var stridePace: CGFloat = 1
    // 새의 날갯짓(stepAir). 지금 몸가짐, 떠 있는지(뛰어오르기 전 웅크림과 내려앉은 직후까지), 발이 떨어졌는지, 날갯짓 박자, 발이 닿은 시각.
    private var air = PetFlight.Pose()
    private var aloft = false
    private var airborne = false
    private var wingPhase: CGFloat = .pi / 2
    private var landedAt: CFTimeInterval = -10
    // 옮겨 나는 길과 지난 시간. 바탕화면은 창을 옮기는 쪽(DesktopPetController.flight)이 정하고, 창이 따라오지 않는 장면은 스스로 되풀이한다(rehearseTrip).
    private(set) var trip: (plan: PetFlight, time: Double)?
    private var nextTrip: CFTimeInterval = 0
    // 반가워 제자리에서 퍼덕이는 길.
    private var flutter: (plan: PetFlight, time: Double)?
    // 나는 까닭이 없어져 스스로 내려앉는 길: 시작한 높이와 지난 시간. 날던 새를 잡았을 때 손끝에 머무는 높이.
    private var descent: (from: CGFloat, time: Double)?
    private var grip: CGFloat?
    // 끌려가는 쪽(-1에서 1). 들고 끄는 쪽으로 몸을 돌리고 기울인다. 떠 있는 동안의 고개와 옆 기울기는 지금 자세에서 이어 옮긴다.
    private var drift: CGFloat = 0
    private var airHead = SCNVector3Zero
    private var airRoll: CGFloat = 0
    // 들린 새가 다리를 버둥거리는 크기(poseAir의 kick을 짧게 따라간다). 날던 새를 잡거나 놓는 프레임에 다리가 툭 벌어지지 않게 한다.
    private var airKick: CGFloat = 0
    // 이번 프레임에 정한 두 날개(poseWing)와 지금 새의 몸을 맡은 쪽, 지난 프레임에 보인 자세, 맡는 쪽이 바뀔 때 남은 차이(carryPose).
    private var wings = Wings()
    private var keeper: Keeper?
    private var shownPose: BirdPose?
    private var carry: (gap: BirdPose, at: CFTimeInterval)?
    private var splicing = false
    // 목을 뺀 거리(x는 앞, y는 위. poseAir)와 이번 프레임의 목표. 몸을 맡는 쪽이 바뀌어도 고개가 툭 내려앉지 않게 짧게 따라간다.
    private var neckOut = CGPoint.zero
    private var neckGoal = CGPoint.zero
    // 자판을 밟는 독수리의 고개를 제자리에 붙박느라 지난 프레임에 몸에서 내린 거리(carryPose).
    private var bobbed: CGFloat = 0
    // 돌아앉는 동안 미뤄 둔 새의 짓(perform). 다 돌아앉으면 시작한다(sitPose).
    private var nextAct: String?
    // 뛰다 멈췄을 때와 앉아서 두리번거릴 때 고개를 돌린 각도. 멈출 때마다 새로 정한다.
    private var glance = SCNVector3Zero
    // 앉아서 두리번거리며 다음에 고개를 돌릴 시각(glanceAround).
    private var nextGlance: CFTimeInterval = 0
    // 올빼미의 고개. 목표를 이 값이 먼저 따라가고 고개(headRest)가 그 뒤를 따라가, 스윽 움직이기 시작해 스윽 멈춘다(gaze).
    private var gazeLead = SCNVector3Zero
    // 올빼미가 인사에 갸웃한 각도(greeted). 두 번 걸러 부드럽게 눕히고 세운다(sitPose).
    private var nodLean: (lead: CGFloat, now: CGFloat) = (0, 0)
    // 올빼미가 고개를 먼저 돌리고 두 발을 옮겨 디디며 돌아앉기 시작한 시각(attention, stepTurn).
    private var shuffleAt: CFTimeInterval = -10
    // 이번 프레임에 올빼미가 고개와 두 발을 제자리에서 옮긴 거리(carryPose).
    private var places = Places()
    // 반가워 퍼덕인 올빼미가 내려앉아 날개를 다 접은 뒤에 할 짓(stepAir).
    private var encore: String?
    // 갈매기의 온몸 자세(PetGull)와, 부위에 마지막으로 넣은 자세. 같은 자세를 매 프레임 다시 쓰지 않는다. 다른 종족이면 nil이다.
    private var gull: PetGull?
    private var gullShown: PetGull.Pose?
    // 지난 프레임의 몸 방향. 먹이 연출이 몸을 돌리는 동안 발을 얼마나 빨리 구를지 정한다.
    private var gullYaw: CGFloat = 0
    // 먹이 연출에서 하는 동작과 시작 시각과 접시의 높이(PetGull.Act), 이번에 외친 횟수(음표), 맥북 자판의 자리(높이, 앞), 부리에 문 간식 조각과 그 크기와 튀어 나오는 자리.
    private var mealAct: (name: String, at: CFTimeInterval, dish: Float)?
    private var cries = 0
    private var desk: SIMD2<Float>?
    private var morsel: (node: SCNNode, size: Float, from: SIMD3<Float>?)?
    // 음식이 놓인 바닥이 갈매기의 발밑보다 높은 정도(mealSpot).
    private var mealFloor: Float = 0
    var power: PetPower = .plugged {
        didSet { if oldValue != power { refreshFrameRate() } }
    }
    private func boost(_ seconds: CFTimeInterval = 1) {
        boostUntil = max(boostUntil, CACurrentMediaTime() + seconds)
        refreshFrameRate()
    }
    private func refreshFrameRate() {
        let boosted = CACurrentMediaTime() < boostUntil
        let lively = liveMood == .held || liveMood == .happy || liveWalking != 0 || mealID != nil || livePetting || quirk != nil
            || lean != .zero || boosted || spinLively
        // 잠깐 최대로 그리는 동안(boost)은 잠의 낮은 박자보다 앞선다. 전에는 자다 뒤척일 때 boost를 불러도 15장 그대로였다(EOLLA-207).
        let resting = ((liveMood == .asleep || liveMood == .sleepy) && mealID == nil && !livePetting && shownWeather == nil || still) && !boosted && !spinLively
        // 30장으로 낮추는 것은 하루 종일 떠 있는 바탕화면 펫(roams)만이다. 관리 창 무대와 첫 만남 알은 가까이 크게 보여 평소에도 60장이다.
        // 크게 움직여도 60장까지만 그린다. 들고 끌 때만 화면 최대(ProMotion 120)로 그려 커서를 바로 따라오게 한다.
        // 배터리와 저전력 모드(발열 포함)에서는 바탕화면 펫을 덜 그린다(power, PetStore.updateRendering).
        // 비와 눈이 내리는 동안은 졸거나 자도 쉬는 박자(15장)로 낮추지 않는다. 빗줄기가 뚝뚝 끊겨 보였다(EOLLA-25).
        let move = liveMood == .held || spinFast ? displayRate : min(displayRate, 60)
        // 손을 번갈아 치고 빨리 칠 때 몸이 초당 7번 통통 튀는 동안은 쉬는 박자보다 많이 그린다(EOLLA-250).
        // 전에는 쉬는 박자(전원 30장, 배터리 24장, 저전력 15장)로 그려 한 번 튈 때 2에서 3장뿐이라 끊겨 약해 보였다.
        // 타자는 몇 시간씩 이어질 수 있어 배터리에서는 40장으로 아낀다(앱 CPU가 30장 4%, 40장 5%, 60장 12.5%, M4 Pro MacBook Pro에서 잼).
        // 40장은 120Hz 화면에서 고르게 나뉜다. 60Hz 화면에서는 고르지 않게 끊기므로 30장으로 둔다.
        let typing = liveWork == .typing || liveWork == .fast
        let tapping = displayRate % 40 == 0 ? 40 : 30
        let desired = switch power {
        case .plugged: resting ? 15 : lively || typing ? move : roams ? 30 : 60
        case .battery: resting ? 10 : lively ? move : typing ? min(move, tapping) : roams ? 24 : 60
        case .saver: resting ? 10 : lively || typing ? min(move, 30) : roams ? 15 : 30
        }
        // 관리 창 무대의 60장 한도(frameRateLimit)도 돌리는 동안만은 넘는다. 손으로 직접 움직이는 순간이라 끊김이 가장 잘 보인다.
        let rate = spinFast ? desired : min(desired, frameRateLimit ?? displayRate)
        if frameRate != rate {
            frameRate = rate
            applyFrameRate()
        }
    }
    private var displayRate: Int { max(60, view?.window?.screen?.maximumFramesPerSecond ?? NSScreen.main?.maximumFramesPerSecond ?? 60) }

    private func applyFrameRate() {
        view?.preferredFramesPerSecond = frameRate
        let rate = Float(frameRate)
        link?.preferredFrameRateRange = CAFrameRateRange(minimum: rate > 60 ? 60 : rate, maximum: rate, preferred: rate)
    }

    // 다른 화면에 가려진 동안(관리 창에서 설정, 만난 친구들, 도움말을 펼쳤을 때)은 장면의 동작과 프레임 구동을 멈춘다.
    func pause(_ paused: Bool) {
        guard scene.isPaused != paused else { return }
        if paused { finishMorph(); settleTransitions(); settleSwap() }
        seenHead = nil
        scene.isPaused = paused
        link?.isPaused = paused
        driver?.fireDate = paused ? .distantFuture : Date()
        if !paused { lastTick = CACurrentMediaTime(); restartRenderWatch() }
    }

    // 장면이 굳었는지와 그 까닭. 바탕화면 펫이 이때 창을 옮겨 다시 붙이거나 화면을 새로 만든다(DesktopPetController.recoverStalledScene).
    // 1. tick: 화면 갱신 신호(link)로 돌고 멈추지 않았는데 2초 넘게 프레임이 오지 않았다. 가장 느린 박자도 초당 10장이다(EOLLA-331).
    // 2. render: tick은 돌며 몸을 움직이는데(걷기, 들림, 숨쉬기) 장면 뷰가 2초 넘게 한 장도 그리지 않았다. 창은 tick이 옮기므로
    //    굳은 자세 그대로 미끄러지듯 걸었고, tick이 도니 1번에 걸리지 않아 앱을 다시 켜야 풀렸다(EOLLA-333, EOLLA-332).
    //    알은 숨을 쉬지 않아 가만히 있으면 그릴 것이 없으므로 보지 않는다.
    enum Stall: String { case tick, render }
    var stall: Stall? {
        guard link != nil, !scene.isPaused else { return nil }
        let now = CACurrentMediaTime()
        if now - lastTick > 2 { return .tick }
        guard let view = view as? PetSCNView, view.isPlaying, now - lastTick < 0.5, key != "egg",
              keyIsWalk || liveMood == .held || breathDepth > 0.002 else { return nil }
        return now - max(view.lastRender, renderSince) > 2 ? .render : nil
    }
    var stalled: Bool { stall != nil }
    // 그림 멈춤을 다시 세기 시작한 때. 장면이 다시 돌거나 장면 뷰가 다른 창에 붙으면 그 전에 그리지 않은 시간은 세지 않는다.
    private var renderSince: CFTimeInterval = 0
    func restartRenderWatch() { renderSince = CACurrentMediaTime() }

    func stopRendering() {
        pause(true)
        drive(false)
        view = nil
    }

    isolated deinit { link?.invalidate(); driver?.invalidate() }

    private func drive(_ on: Bool) {
        if on, driver == nil, link == nil {
            lastTick = CACurrentMediaTime()
            restartRenderWatch()
            if let view {
                linkTarget.onFrame = { [weak self] in self?.tick(at: $0) }
                let link = view.displayLink(target: linkTarget, selector: #selector(FrameLink.step(_:)))
                link.add(to: .main, forMode: .common)
                link.isPaused = scene.isPaused
                self.link = link
                applyFrameRate()
                return
            }
            // 화면에 붙지 않은 장면(검증 프로그램)은 타이머로 돈다.
            let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] timer in
                MainActor.assumeIsolated {
                    guard let self else { timer.invalidate(); return }
                    self.tick()
                }
            }
            if scene.isPaused { timer.fireDate = .distantFuture }
            RunLoop.main.add(timer, forMode: .common)
            driver = timer
        } else if !on, driving {
            finishMorph()
            dropWhirl()
            driver?.invalidate()
            driver = nil
            link?.invalidate()
            link = nil
            lift = 0
            rise = 0
            raise = 0
            foldWings()
            dropCarry()
            layWings(wings)
            trip = nil
            drop = nil
            landingUpdate = nil
            touchdown = nil
            resetSway()
            sway.position = SCNVector3Zero
            swapOffset = SCNVector3Zero
            seenHead = nil
            sway.scale = SCNVector3(1, 1, 1)
            // 움직임 줄이기에서는 숨쉬기와 폴짝이 없다. 졸 때 웅크림은 animate가 몸에 바로 준다.
            plop = nil
            bounce.position = SCNVector3Zero
            bounce.scale = SCNVector3(1, 1, 1)
            yawSpeed = 0
            shuffling = 0
            shuffle = 0
            breathDepth = 0
            crouch = 1
            stretchAt = nil
            stretchCut = nil
            hopAt = -10
            snowHops = []
            happyAt = -10
            nodAt = -10
            yawnAt = -10
            frillRamp = 0
            petRamp = 0
            // 버릇은 프레임 구동이 그리므로 같이 멈춘다. 남은 눈꺼풀과 혀는 뒤이어 부르는 animate가 되돌린다(resetPose).
            quirk = nil
            quirkCut = nil
            puffed = 1
            sagged = 0
            slimmed = 0
            encore = nil
            poseBody = nil
            workPosing = false
            workSwitch = nil
            if let model = Self.model(key) {
                yaw = keyIsWalk ? walkSide * CGFloat(model.yaw) : restYaw(key)
                turn.eulerAngles.y = yaw
                mirrorForYaw()
            }
        }
    }

    // 물범이 기어갈 때 창 속도에 곱하는 값. 가슴을 들며 앞지느러미로 밀 때 빠르고, 내려놓고 쉴 때 느리다. 한 걸음의 평균은 1이다.
    // 먹이로 걸어갈 때는 쓰지 않는다(일정한 속도, EOLLA-306).
    private var crawlSurge: CGFloat { keyIsWalk && keyUndulates ? 1 + 0.65 * cos(stride - 0.8) * gait : 1 }

    // 네 발 걸음의 박자(rate, 초당 라디안)와 다리마다 앞뒤로 흔드는 각도(swing, 라디안).
    // 딛고 있는 발은 땅에 붙어 있어야 하므로, 발이 반 걸음에 젓는 거리가 그동안 몸이 나간 거리와 같게 다리 길이와 실제 속도로 정한다.
    // 전에는 박자와 각도가 종족마다 정해져 있어, 강아지는 발이 몸보다 두 배 많이 저어 제자리에서 헛돌고
    // 다리가 짧은 웰시코기는 발이 반만 저어 몸이 미끄러졌다(EOLLA-362 측정).
    private struct Footing { var rate: CGFloat; var swing: [CGFloat] }
    private static var footings: [String: Footing] = [:]
    // 걸을 때 몸을 좌우로 비트는 각도. 도마뱀은 크게, 등딱지가 단단한 거북과 강아지는 조금, 고양이는 비틀지 않는다.
    // 거북은 0.14였는데 넓은 몸이 돌며 한쪽 발만 끌려 반으로 줄였다(EOLLA-362).
    private var walkTwist: CGFloat { key.hasPrefix("cat-") ? 0 : key.hasPrefix("dog-") ? 0.03 : key.hasPrefix("turtle-") ? 0.07 : 0.14 }
    private func footing() -> Footing {
        // 화면 쪽으로 달리는 장면(보물상자)은 나아가는 거리가 화면에 보이지 않아 정한 값으로 달린다.
        if heading != nil { return Footing(rate: running ? 16 : 11, swing: [0.9, 0.9, 0.9, 0.9]) }
        let id = "\(key) \(running ? "run" : mealWalking ? "meal" : sulky ? "sulk" : "walk")"
        if let known = Self.footings[id] { return known }
        let cat = key.hasPrefix("cat-"), dog = key.hasPrefix("dog-")
        // 종족마다 다른 박자(고양이는 사뿐사뿐, 강아지는 잰걸음)를 바탕으로 두고 다리 각도를 먼저 맞춘다.
        // 시무룩하거나 먹이로 걸어갈 때는 천천히 가므로 발도 느리게 딛는다.
        let beat: CGFloat = running ? 16 : mealWalking || sulky ? 7 : cat ? 9 : dog ? 12 : 11
        // 초당 나아가는 거리(칸). 바탕화면 창의 걷기, 시무룩, 달리기 속도(DesktopPetController.advanceWandering)와 먹이로 걷는 속도다.
        // 달릴 때는 발이 조금 더 저어도 몸이 떠 있는 동안이라 헛돌아 보이지 않는다.
        let speed = mealWalking && !running ? 5.5 : DesktopPetController.pace(runs: running, sulky: sulky) * Self.viewScale(Self.baseID(key)) / 90
        let reach = speed * (running ? 1.05 : 1) * .pi / 2
        let most: CGFloat = running ? 1.1 : cat ? 0.6 : 0.85
        let side = abs(sin(modelYaw + Self.walkYawExtra + (running ? 0.2 : 0)))
        let feet = Self.model(key).map { Self.shape(of: $0).feet } ?? []
        guard feet.count == 4, side > 0.3, feet.allSatisfy({ $0.length > 0.5 }) else {
            return Footing(rate: beat, swing: [0.7, 0.7, 0.7, 0.7])
        }
        // 몸을 비틀면 앞발은 덜 젓고 뒷발은 더 젓는다. 그만큼 다리 각도로 채운다.
        let twist = feet.map { abs($0.x) * side * (running ? 0 : walkTwist) }
        // 다리 각도만으로 모자라면(짧은 다리) 박자를 올리고, 다리가 너무 조금 움직이면(긴 다리로 천천히) 박자를 내린다.
        let room = feet.indices.map { side * feet[$0].length * sin(most) - ($0 < 2 ? twist[$0] : -twist[$0]) }.min() ?? 1
        let least = side * (feet.map(\.length).min() ?? 1) * sin(0.3)
        let rate = min(24, reach / min(room, max(least, reach / beat)))
        let swing = feet.indices.map { index -> CGFloat in
            let need = reach / rate + (index < 2 ? twist[index] : -twist[index])
            return asin(max(0, min(sin(most), need / (side * feet[index].length))))
        }
        let result = Footing(rate: rate, swing: swing)
        Self.footings[id] = result
        return result
    }

    // 떨어진 꼬리는 숨기고, 다시 자랄 때는 작게 시작해 커진다.
    // 먼저 다 자란 화면이 tailGoneAt을 지우므로, 그때 숨었거나 자라던 다른 화면의 꼬리도 제 크기로 되돌린다.
    // 전에는 숨은 꼬리만 되돌려서 자라던 꼬리가 작은 채로 남았다(EOLLA-386).
    private func applyTail(_ now: CFTimeInterval) {
        guard let tail = parts["tail"] else { return }
        guard shedsTail, let gone = Self.tailGoneAt else {
            if tail.isHidden || tailSize != 1 {
                tail.isHidden = false
                tail.scale = SCNVector3(1, 1, 1)
                tailSize = 1
            }
            return
        }
        let grown = CGFloat(now - gone - Self.tailRegrow)
        if grown <= 0 {
            tail.isHidden = true
        } else {
            let k = min(1, grown / 1.5)
            // 프레임 구동이 없는 화면(움직임 줄이기, 그림)은 자라는 중간 크기로 멈추므로 다 자란 크기로 보인다.
            let size = driving ? 0.05 + 0.95 * k : 1
            tail.isHidden = false
            tail.scale = SCNVector3(size, size, size)
            tailSize = size
            if k >= 1 { Self.tailGoneAt = nil }
        }
    }

    // 꼬리가 쏙 빠져 흔든 쪽으로 멀찍이(17칸, 창 안쪽까지) 날아가 떨어지고, 바닥에서 꿈틀대다 사라진다. 가까이 떨어지면 몸에 가려 잘 안 보였다.
    private func dropTail(side: CGFloat) {
        guard shedsTail, Self.tailGoneAt == nil, let tail = parts["tail"], !tail.isHidden else { return }
        let piece = tail.clone()
        // 보이던 자리와 방향 그대로 떼어 낸다. 왼쪽을 보던 펫은 거울상이라, 세계 변환을 통째로 넣으면 SceneKit이 세 축의 크기를
        // 모두 음수로 나눠 바닥에 눕힌 꼬리의 위아래가 뒤집힌다. 음수는 x축에만 남긴다(EOLLA-373).
        let world = tail.simdWorldTransform
        var axes = simd_float3x3(simd_make_float3(world.columns.0), simd_make_float3(world.columns.1), simd_make_float3(world.columns.2))
        let size = SIMD3(simd_length(axes.columns.0) * (axes.determinant < 0 ? -1 : 1), simd_length(axes.columns.1), simd_length(axes.columns.2))
        axes = simd_float3x3(axes.columns.0 / size.x, axes.columns.1 / size.y, axes.columns.2 / size.z)
        piece.simdPosition = simd_make_float3(world.columns.3)
        piece.simdOrientation = simd_quatf(axes)
        piece.simdScale = size
        // 조명은 받되 클릭 판정에서는 빠진다.
        piece.categoryBitMask = PetEffects.foodMask
        scene.rootNode.addChildNode(piece)
        let fall = SCNAction.group([.move(to: SCNVector3(max(-19, min(19, piece.position.x + side * 17)), 0.5, piece.position.z), duration: 0.5), .rotateTo(x: 0, y: .pi / 2, z: 0, duration: 0.45, usesShortestUnitArc: true)])
        fall.timingMode = .easeIn
        // 옆으로 90도 누운 뒤에는 SceneKit이 각을 반대쪽(-90도)으로 읽어, 각을 더하는 rotateBy(x:y:z:)로 꿈틀대면 첫 프레임에 앞뒤가 뒤집혔다(EOLLA-373).
        // 축으로 돌리면 지금 방향에서 이어진다.
        var wiggle: [SCNAction] = []
        for step in 0..<18 {
            let amount = 0.35 * (1 - CGFloat(step) / 18)
            wiggle.append(.rotate(by: (step % 2 == 0 ? 1 : -1) * amount, around: SCNVector3(0, 1, 0), duration: 0.13))
        }
        piece.runThenRemove(.sequence([fall] + wiggle + [.scale(to: 0.01, duration: 0.3)]))
        Self.tailGoneAt = CACurrentMediaTime()
        tail.isHidden = true
        effects.burst(at: piece.position, count: 6, distance: 3...6, size: 0.7)
    }

    // 달릴 때 뒤로 날리는 작은 블록.
    // 달리는 동안 초당 14개씩 생기므로 도형과 재질은 무늬색, 배색 하나씩만 만들어 두고 같이 쓴다. 크기는 노드 배율로 정한다.
    private lazy var trailBoxes: [(box: SCNBox, slot: String)] = ["stripe", "belly"].map { slot in
        let material = SCNMaterial()
        material.lightingModel = .constant
        let box = SCNBox(width: 1, height: 1, length: 1, chamferRadius: 0)
        box.materials = [material]
        return (box, slot)
    }
    private func trail() {
        let pick = trailBoxes[Bool.random() ? 0 : 1]
        guard let source = materials[pick.slot]?.diffuse.contents else { return }
        // 색이 바뀌었을 때만 칠한다(같은 색 객체를 다시 넣지 않는다).
        if pick.box.firstMaterial?.diffuse.contents as AnyObject? !== source as AnyObject { pick.box.firstMaterial?.diffuse.contents = source }
        let size = CGFloat.random(in: 0.6...1.1)
        let node = SCNNode(geometry: pick.box)
        node.scale = SCNVector3(size, size, size)
        node.categoryBitMask = PetEffects.effectMask
        // 엉덩이 끝에서 나와 땅에 남듯 뒤로 밀린다. 몸보다 뒤에 두어 겹치는 부분은 몸에 가린다.
        // 전에는 옆구리 앞에서 나와 펫을 따라와, 몸에 점이 찍혔다 사라지는 것처럼 보였다(EOLLA-364).
        let side = abs(sin(yaw)), rump = modelRump
        node.position = SCNVector3(-walkSide * (rump.back * side + rump.half * abs(cos(yaw)) - 0.5), CGFloat.random(in: 1...5), -12)
        scene.rootNode.addChildNode(node)
        node.runThenRemove(.group([.moveBy(x: -walkSide * CGFloat.random(in: 5...9), y: 0, z: 0, duration: 0.45), .rotateBy(x: 0, y: 0, z: CGFloat.random(in: -2...2), duration: 0.45), .scale(to: 0.01 * size, duration: 0.45)]))
    }

    // 바탕화면 펫 아래의 그림자. 뜬 높이만큼 작고 옅어진다.
    // 그림자 너비는 모델이 바뀌면(앉기, 잠들기, 일어서기) 자세를 잇는 동안 따라 옮긴다(dt). 전에는 잠든 넓은 몸으로 바뀌는 프레임에 툭 넓어졌다.
    private func placeShadow(height: CGFloat, hidden: Bool, faint: Bool, dt: CGFloat? = nil) {
        // 방향을 정해 달리는 장면(보물상자)도 발밑에 그림자를 둔다.
        guard roams || heading != nil, !silhouette else { return }
        if shadow == nil {
            let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
                NSGradient(colors: [NSColor.black, NSColor.black.withAlphaComponent(0.6), NSColor.black.withAlphaComponent(0)], atLocations: [0, 0.55, 1], colorSpace: .sRGB)?
                    .draw(in: NSBezierPath(ovalIn: rect), relativeCenterPosition: .zero)
                return true
            }
            let plane = SCNPlane(width: 2, height: 2)
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = image
            material.writesToDepthBuffer = false
            material.isDoubleSided = true
            plane.materials = [material]
            let node = SCNNode(geometry: plane)
            node.categoryBitMask = PetEffects.effectMask
            node.renderingOrder = -10
            scene.rootNode.addChildNode(node)
            shadow = node
        }
        guard let shadow else { return }
        let k = max(0.35, 1 - height / 20)
        let faintness: CGFloat = faint ? 1 : 0
        if let dt, shadowShown > 0 {
            shadowShown = Self.approach(shadowShown, shadowHalf, dt: dt, tau: 0.08)
            if abs(shadowShown - shadowHalf) < 0.005 { shadowShown = shadowHalf }
            shadowFaint = Self.approach(shadowFaint, faintness, dt: dt, tau: 0.08)
            if abs(shadowFaint - faintness) < 0.005 { shadowFaint = faintness }
        } else {
            shadowShown = shadowHalf
            shadowFaint = faintness
        }
        Self.place(shadow, at: SCNVector3(sway.position.x + turn.position.x, -0.4, -40))
        Self.resize(shadow, to: SCNVector3(shadowShown * k, 1.5 * k, 1))
        let opacity = hidden ? 0 : (0.28 - 0.18 * shadowFaint) * k
        if shadow.opacity != opacity { shadow.opacity = opacity }
    }

    // 프레임 구동에서 같은 값은 다시 쓰지 않는다. 쉬는 동안 그림자와 몸의 위치, 크기는 그대로인데
    // 매 프레임 다시 넣어 장면 변경 알림만 늘었다(출시 전 점검, 2026-11-17).
    private static func place(_ node: SCNNode, at position: SCNVector3) {
        if !SCNVector3EqualToVector3(node.position, position) { node.position = position }
    }

    private static func resize(_ node: SCNNode, to scale: SCNVector3) {
        if !SCNVector3EqualToVector3(node.scale, scale) { node.scale = scale }
    }

    // 앉거나 잘 때의 방향. 모델은 오른쪽을 보고 만들어져 있어서 왼쪽을 볼 때는 yaw를 반대로 돌린다.
    // 알은 방향을 바꾸지 않고, 걷기 모델은 걷는 쪽이 정한다.
    private func restYaw(_ id: String) -> CGFloat {
        id == "egg" ? modelYaw : facing * modelYaw
    }

    // 왼쪽을 볼 때는 모델을 반대로 돌리지 않고 오른쪽 모습을 거울처럼 뒤집는다.
    // 모델은 오른쪽을 볼 때 보이는 면만 다듬어져 있어서, 반대로 돌리면 꼬리 쪽 옆면이 드러나 머리와 손이 몸에서 떨어져 보였다(사용자 제보).
    // 오른쪽 모습의 거울상은 yaw 부호를 바꾸고 x를 -1로 뒤집은 것과 같다(x축 기울기 0.22는 거울과 바꿔 써도 같다).
    //
    // 돌아설 때는 납작하게 뒤집지 않고 몸을 3D로 돌린다(사용자 요청). 몸이 정면을 지나는 순간에 거울상으로 바꾼다.
    // 정면에서는 좌우가 거의 같아서 바뀌는 게 보이지 않는다. 옆으로 뻗은 꼬리만 반대쪽으로 튀므로,
    // 앉은 모델은 도는 동안 꼬리를 몸 뒤로 넘겼다가(tuck) 돌아선 쪽으로 다시 내민다. 걷기 모델은 꼬리가 뒤로 곧아서 그대로 바꾼다.
    // 정면 부근의 작은 흔들림에는 바꾸지 않는다(0.10라디안을 넘어야 바꾼다).
    //
    // 거북은 뒤집지 않고 그대로 돌린다(EOLLA-359). 등 위 나무, 산호, 등 위 친구와 등딱지 무늬가 좌우가 달라, 뒤집는 프레임에 반대쪽으로 순간 이동했다.
    // 거북은 머리, 팔, 꼬리가 모두 몸 가운데 줄을 기준으로 좌우가 같아서 반대쪽에서 봐도 떨어져 보이는 곳이 없다.
    private static func mirrors(_ id: String) -> Bool { !id.hasPrefix("turtle-") }
    // 지금 모델을 뒤집는지. 모델을 만들 때 정한다(rebuild).
    private var mirrors = true
    // 화면에서 보고 있는 쪽(오른쪽 1, 왼쪽 -1).
    private var seenSide: CGFloat { mirrors ? mirrorSide : turn.eulerAngles.y < 0 ? -1 : 1 }
    private var mirrorSide: CGFloat = 1
    // 꼬리를 넘긴 정도(0에서 1). tuckRamp가 일정한 빠르기로 오가고 tuck은 그 처음과 끝을 부드럽게 한 값이다.
    // 전에는 목표로 지수처럼 다가가 첫 프레임에 40도 가까이 돌았고, 85%만 넘긴 채 거울상을 바꿔 꼬리 끝이 40px쯤 튀었다(2026-12-09 측정).
    private var tuck: CGFloat = 0
    private var tuckRamp: CGFloat = 0
    private var tuckApplied: CGFloat = 0
    // 꼬리를 넘기는 시간과 다시 내미는 시간(초).
    static let tuckIn: CGFloat = 0.25
    static let tuckOut: CGFloat = 0.32
    // 다 넘겼을 때 꼬리를 돌리는 각도. 꼬리 가운데가 몸 바로 뒤에 오게 모델마다 정한다(rebuild).
    // 전에는 모든 모델이 90도였는데, 앞까지 감싼 고양이 꼬리는 덜 넘어가 거울상을 바꾸는 순간 꼬리 끝이 옆으로 튀었다.
    private var tuckSpan: CGFloat = .pi / 2
    // 다 넘겼을 때 꼬리를 옆으로 옮기는 거리. 들린 고양이와 도마뱀은 꼬리를 옆구리로 늘어뜨려서(FB-16), 돌리지 않고 몸 가운데로 옮겨 넘긴다(Shape.hang).
    // 전에는 들린 채 화면 가운데를 지날 때 바로 바꿔, 꼬리가 한 프레임에 반대쪽 옆구리로 8칸까지 튀었다(EOLLA-388).
    private var tuckShift: CGFloat = 0
    // 앉은 꼬리를 다 넘겼을 때 줄이는 정도. 제 크기로는 옆으로 휜 고양이 꼬리와 푸들 꼬리가 몸 뒤에서 몸 옆으로 조금 나와,
    // 거울상을 바꾸는 한 프레임에 나온 자리가 반대쪽으로 바뀌었다(EOLLA-383). 70%로 그리면 몸에 가려진다.
    private static let tuckShrink: CGFloat = 0.3
    // 자세를 잇는 동안 꼬리가 옆과 뒤 사이를 도는 중이면 걷기와 잠 모델도 꼬리를 넘긴 뒤에 바꾼다(beginMorph).
    // 앉았다 일어나 반대쪽으로 걸을 때 아직 옆으로 뻗은 꼬리가 거울상과 함께 반대쪽으로 80px 넘게 튀었다.
    // 몸 가운데 줄에 있는 꼬리(넘길 각도 0)는 넘기지 않고 바로 바꾼다. 기다리면 정면에서 괜히 멈칫한다.
    private var tucksTail: Bool {
        guard !key.isEmpty, key != "egg", gull == nil else { return false }
        if tuckShift != 0 { return true }
        if !keyIsWalk, !keyIsSleep, tuckSpan != 0 { return true }
        return morphTracks.contains { ($0.sweep ?? 0) != 0 }
    }
    // want는 돌아가려는 각도다. 프레임 구동에서만 준다. 주지 않으면 바로 바꾼다.
    // holds면 꼬리를 다 넘길 때까지 몸이 정면을 넘어 돌지 않게 붙잡는다. 동작(SCNAction)이 몸을 돌리는 먹이 연출에서는 붙잡지 않고,
    // 부르는 쪽이 꼬리를 먼저 넘긴 뒤에 돌린다(startMeal).
    private func mirrorForYaw(dt: CGFloat? = nil, want: CGFloat? = nil, holds: Bool = true) {
        let angle = turn.eulerAngles.y
        var side = mirrorSide
        if angle < -0.10 { side = -1 }
        if angle > 0.10 || !mirrors { side = 1 }
        // 새가 잠들고 깨며 자세를 잇는 동안(0.5초 안쪽)은 정면에서 기다렸다가 거울상을 바꾼다. 바로 바꾸면 이어 주던 고개가 한 프레임에 반대로 넘어갔다.
        if dt != nil, holds, keyFlies, side != mirrorSide, !morphTracks.isEmpty {
            let limit: CGFloat = mirrorSide > 0 ? -0.10 : 0.10
            yaw += limit - angle
            yawSpeed = 0
            turn.eulerAngles.y = limit
            side = mirrorSide
        }
        if let dt, let want, mirrors, tucksTail {
            // 반대쪽으로 돌기 시작하면 꼬리부터 몸 바로 뒤로 넘기고, 다 넘어간 뒤에 거울상을 바꾼다.
            // 몸 바로 뒤로 간 꼬리는 거울상을 바꿔도 같은 자리이고, 정면을 보는 몸에 가려 거의 보이지 않는다.
            let turning = (want < -0.10 && mirrorSide > 0) || (want > 0.10 && mirrorSide < 0)
            if side != mirrorSide {
                if tuckRamp >= 1 {
                    mirrorSide = side
                } else if holds {
                    let limit: CGFloat = mirrorSide > 0 ? -0.10 : 0.10
                    yaw += limit - angle
                    yawSpeed = 0
                    turn.eulerAngles.y = limit
                }
            }
            let target: CGFloat = turning || side != mirrorSide ? 1 : 0
            if tuckRamp < target { tuckRamp = min(target, tuckRamp + dt / Self.tuckIn) }
            if tuckRamp > target { tuckRamp = max(target, tuckRamp - dt / Self.tuckOut) }
            tuck = tuckRamp * tuckRamp * (3 - 2 * tuckRamp)
        } else {
            mirrorSide = side
            tuckRamp = 0
            tuck = 0
        }
        if turn.scale.x != mirrorSide {
            // 걷는 중에 거울상을 바꾸면 왼발과 오른발이 서로 바뀌어 디디던 발과 비튼 몸이 한 프레임에 반대로 튀었다.
            // 걸음 박자를 반 바퀴 옮기면 바뀐 쪽 발이 그대로 이어 딛는다. 물범은 양쪽 지느러미를 같이 젓고 고개, 꼬리, 몸만 두 박자에 한 번 좌우로 흔들므로
            // 한 바퀴를 옮긴다. 그러면 흔들던 쪽만 바뀐다(EOLLA-367). 참새는 두 발을 모아 뛰어 좌우가 같으므로 옮기지 않는다.
            if keyIsWalk, !keyHops { stride += keySwims ? 2 * .pi : .pi }
            // 갸웃한 고개(z)와 두리번거리느라 옆으로 돌린 고개(y, 새)도 거울상에서는 반대로 보인다. 보이는 각도가 이어지게 뒤집는다. 먹이 연출의 고개는 mealGlance가 맞춘다.
            // 독수리는 어느 쪽을 보고 앉든 양수가 외면, 음수가 곁눈질이므로(stareAround) 볼 곳은 그대로 두고 지금 각도(headRest)만 뒤집어 천천히 옮긴다.
            headTilt = -headTilt
            if !keyStruts { glance = Self.mirrored(glance) }
            if gull != nil {
                // 갈매기는 두 발과 목까지 온몸의 좌우를 바꾼다.
                airRoll = -airRoll
                gull?.flip()
                placeGull()
            } else {
                if sitPosing { turnOver() }
                else if mealGlance == nil, let head = parts["head"], !head.hasActions { head.eulerAngles = SCNVector3(head.eulerAngles.x, keyFlies ? -head.eulerAngles.y : head.eulerAngles.y, -head.eulerAngles.z) }
                if keyFlies { mirrorBird() }
            }
            turn.scale = SCNVector3(mirrorSide, 1, 1)
            recenterWeather()
        }
    }

    // 걷거나 들린 자세의 좌우를 바꾼다. 거울상을 바꾸며 옮긴 걸음 박자(mirrorForYaw)나 바뀐 쪽(mirrorSide)으로 다시 맞춘 자세와 같다.
    // 고개의 기울기(z)는 mirrorForYaw가 바꿨다.
    private func strideOver() {
        body.eulerAngles = Self.mirrored(body.eulerAngles)
        if let head = parts["head"] { head.eulerAngles.y = -head.eulerAngles.y }
        if let tail = parts["tail"] { tail.eulerAngles = Self.mirrored(tail.eulerAngles) }
        for (left, right) in [("legFL", "legFR"), ("legBL", "legBR")] {
            guard let left = parts[left], let right = parts[right] else { continue }
            (left.eulerAngles, right.eulerAngles) = (Self.mirrored(right.eulerAngles), Self.mirrored(left.eulerAngles))
        }
    }

    // 넘긴 꼬리를 자세 계산 앞에서 되돌리고(untuck) 끝에서 다시 얹는다. 자세 계산은 넘기지 않은 각도를 기준으로 한다.
    private func untuckTail() {
        if tuckApplied != 0 { parts["tail"]?.eulerAngles.y -= tuckApplied }
        tuckApplied = 0
    }

    private func tuckTail() {
        guard let tail = parts["tail"] else { return }
        if tuckShift != 0, let base = basePositions["tail"] {
            tail.position.x = base.x + tuck * tuckShift
        } else if tuckSpan != 0 {
            let size = tailSize * (1 - Self.tuckShrink * tuck)
            Self.resize(tail, to: SCNVector3(size, size, size))
        }
        guard tuck > 0 else { return }
        tuckApplied = tuck * tuckSpan
        tail.eulerAngles.y += tuckApplied
    }

    // 이 시각까지는 창 자리로 바라보는 쪽을 바꾸지 않는다(endMeal).
    private var facingHeldUntil: CFTimeInterval = 0

    // 창이 놓인 자리로 바라보는 쪽을 정한다. 창이 화면에 붙은 뒤 처음에는 돌아서는 모습 없이 바로 맞춘다.
    private func updateFacing() {
        // 다 먹고 화면 가운데의 반대쪽을 보며 앉았으면 한동안 그쪽을 본다(endMeal). 다시 걷거나 먹으면 그만 붙잡는다.
        if keyIsWalk || mealID != nil { facingHeldUntil = 0 }
        if CACurrentMediaTime() < facingHeldUntil { return }
        #if DEBUG
        // 확인용 렌더링에서 바라보는 쪽을 정해 본다(창이 없는 장면은 늘 오른쪽).
        if let forced = Self.debugFacing { facing = forced; return }
        #endif
        guard roams, let window = view?.window, let screen = window.screen ?? NSScreen.main, screen.frame.width > 0 else { return }
        facing = max(-1, min(1, (screen.frame.midX - window.frame.midX) / (screen.frame.width / 4)))
        if !facingKnown {
            facingKnown = true
            if mealID == nil, !key.isEmpty, !keyIsWalk {
                yaw = restYaw(key)
                turn.eulerAngles.y = yaw
                mirrorForYaw()
            }
        }
    }

    private func tick(at frameTime: CFTimeInterval? = nil) {
        guard !scene.isPaused else { return }
        defer { seenHead = nil }
        // 화면 갱신 신호가 오면 그 프레임이 화면에 나올 시각으로 센다. 앞 프레임보다 앞설 수는 없게 막는다.
        // 신호의 시각이 실제 시각과 1초 넘게 어긋나면(크게 앞서거나 멈춤) 실제 시각을 쓴다. 한 번이라도 크게 앞선 값을 받으면
        // 그 뒤로 dt가 0이 되어 자세가 굳은 채, 다른 시계로 걷는 창만 미끄러지듯 움직였다(EOLLA-333, EOLLA-332).
        let wall = CACurrentMediaTime()
        if lastTick > wall + 1 { lastTick = wall }
        let target = frameTime.map { $0.isFinite && abs($0 - wall) <= 1 ? $0 : wall } ?? wall
        let now = max(lastTick, target)
        let dt = CGFloat(min(0.05, now - lastTick))
        lastTick = now
        // 산호 정원 거북 버릇(fish) 동안은 등 위 물고기가 세 배 빠르게 헤엄친다.
        moveBuddy(quirk == "fish" && quirkCut == nil ? dt * 3 : dt)
        // 창 이동도 발 동작과 같은 화면 박자에서 갱신한다.
        if let interaction = (view as? PetSCNView)?.interaction {
            interaction.advanceWandering(surge: crawlSurge)
            stridePace = interaction.stridePace
            trip = interaction.flight
            interaction.soar(aloft && raise > keyFlight.bubbleLimit)
            interaction.engage(keyFlies && (quirk != nil || stretchAt != nil || nextAct != nil))
            interaction.refreshMouseRouting()
            // 창이 정수 pt로만 옮겨지고 남은 소수 자리(DesktopPetController.walkNudge)를 장면 단위로 바꿔 펫을 옮겨 그린다(EOLLA-206).
            // 정사영 카메라의 orthographicScale은 화면 높이의 절반이다.
            if let view, view.bounds.height > 0, let scale = camera.camera?.orthographicScale {
                walkNudge = interaction.walkNudge * 2 * scale / view.bounds.height
            }
        } else {
            rehearseTrip(now, dt: dt)
        }
        // 창을 먼저 옮기는 동안과 걷는 동안만 맞춘다. 다 옮긴 뒤 걷기 전까지는 창, 펫, 음식이 그대로다.
        if mealWalk != nil || mealLead.map({ now < $0.start + $0.duration }) == true {
            stepMealWalk(now, interaction: (view as? PetSCNView)?.interaction)
        }
        // 들린 모델을 다 눕혔으면(떨어지기를 멈췄을 때도) 미뤄 둔 갱신으로 앉은 모델로 잇는다. 떨어지기는 이어 가고 바닥은 settleDrop이 받친다.
        // 갱신은 모델을 다시 만들고 기분 동작을 걸므로 장면 묶음(SCNTransaction) 밖에서 부른다.
        if let fall = drop, !fall.turnedOver, fall.turned(now) { drop?.turnedOver = true }
        // 날던 새는 내려앉아 날개를 접은 뒤에(stepAir), 콩 뛰던 새는 발이 닿은 뒤에, 날개를 편 채 잠들 새는 날개를 접은 뒤에 잇는다.
        if let pending = landingUpdate, drop?.turnedOver ?? true, !aloft, !midHop, !(liveMood == .asleep && wingsOut) {
            landingUpdate = nil
            encore = nil
            pending()
        }
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        defer { SCNTransaction.commit() }
        untuckTail()
        wings = Wings()
        places = Places()
        neckGoal = .zero
        let t = CGFloat(now - started)
        let held = liveMood == .held
        let walkModel = keyIsWalk
        let asleep = liveMood == .asleep || liveMood == .sleepy || keyIsSleep
        let busy = mealID != nil && !mealWalking
        // 들렸을 때는 네 발 모델을 세운다. 네 발 모델이 있어야 한다.
        // 헤엄치는 종족(바다거북)은 목덜미로 매달리지 않고, 들린 채 공중에서 지느러미를 버둥거린다.
        let swimmer = keySwims
        // 육지거북(육지거북, 숲 정원)도 목덜미로 매달리지 않고 평소 자세 그대로 들려 다리를 버둥거린다.
        // 세워서 배를 보이면 등딱지 무늬와 등 위 정원이 사라져 거북으로 읽히지 않았다(사용자 결정, 2026-12-17).
        let shelled = key.hasPrefix("turtle-")
        // 새도 매달리지 않고 제자리에서 날갯짓한다.
        let hanging = held && walkModel && !swimmer && !shelled && !keyFlies
        let upright = hanging
        // 놓아 떨어지는 동안 들린 모델이 남아 있으면 그대로 세운 몸을 눕힌다.
        let dropping = !held && walkModel && !swimmer && !shelled && !keyFlies && drop != nil
        stepThought(now, dt: dt, awake: !busy && !held && !asleep && !walkModel && !aloft)

        let windowX = view?.window?.frame.origin.x
        updateFacing()

        // 들고 1.2초 안에 방향을 여섯 번 넘게 아주 세게(초당 1500pt쯤) 바꿔야 꼬리가 떨어진다. 프레임 수와 상관없이 속도로 잰다.
        // 그냥 끌어 옮기다가 떨어지지 않도록 문턱을 높게 둔다.
        if held, let windowX, let lastWindowX {
            let dx = windowX - lastWindowX
            if abs(dx) >= 600 * max(dt, 1.0 / 240) { heldAt = max(heldAt, now - 0.5) }
            if hanging, shedsTail, abs(dx) >= 1500 * max(dt, 1.0 / 240), Self.tailGoneAt == nil {
                let side: CGFloat = dx > 0 ? 1 : -1
                if side != lastShake {
                    lastShake = side
                    shakes.append(now)
                }
                shakes.removeAll { now - $0 > 1.2 }
                if shakes.count >= 6 {
                    shakes = []
                    dropTail(side: side)
                }
            }
        }
        let pull = held && dt > 0 ? windowX.flatMap { x in lastWindowX.map { (x - $0) / dt } } ?? 0 : 0
        lastWindowX = windowX
        if wasHeld, !held { releasedAt = now }
        if held, !wasHeld {
            shakes = []
            lastShake = 0
            heldAt = now
            drop = nil
            // 막 내려앉은 새를 다시 잡으면 눌린 몸을 마저 편다. 바로 지우면 몸이 한 프레임에 1.6칸 늘어났다.
            if !keyFlies { touchdown = nil }
        }
        wasHeld = held
        stepAir(now, dt: dt, pull: pull)
        lift += ((held && !walkModel ? 0.8 : 0) - lift) * min(1, dt * (held ? 16 : 12))
        // 다 내려온 값은 0으로 맞춘다. 0에 끝없이 다가가기만 하면 쉬는 동안에도 몸 위치가 매 프레임 조금씩 바뀌어 다시 써졌다.
        if !held, abs(lift) < 0.0005 { lift = 0 }
        // 세운 몸 전체가 화면 가운데(카메라 높이 10)에 오도록 들어 올린다.
        // 세우면 머리가 앞 끝보다 6칸쯤 더 올라간다. 꼬리는 뒤 끝까지 내려간 뒤 등 쪽으로 말린다.
        if var fall = drop {
            // 놓은 몸은 세웠던 몸을 앞으로 눕힌다. 시간의 제곱으로 눕혀 넘어지는 나무처럼 처음에는 천천히, 끝에 가까울수록 빠르게 넘어간다.
            // 바닥에 닿지 않은 몸은 중력으로 떨어진다. 바닥은 부위를 다 옮긴 뒤에 본다(settleDrop).
            fall.velocity -= Self.gravity * dt
            raise += fall.velocity * dt
            let x = min(1, CGFloat(now - fall.at) / fall.turnover)
            rise = fall.rise * (1 - x * x)
            drop = fall
        } else {
            rise += ((upright ? 1 : 0) - rise) * min(1, dt * 14)
            // 새의 높이는 stepAir가 정했다.
            if !aloft { raise += ((upright ? 10 - (modelFront + 6 + modelBack) / 2 : 0) - raise) * min(1, dt * 12) }
        }
        if !upright, !aloft {
            if abs(rise) < 0.0005 { rise = 0 }
            if abs(raise) < 0.0005 { raise = 0 }
        }

        // 눌렸다 펴지기: 자세 모델이 바뀐 직후와 놓아 바닥에 닿은 직후. 0에서 시작해 눌렸다가 펴진다.
        // 전에는 바뀐 첫 프레임부터 7% 눌린 채 시작해 몸이 한 프레임에 툭 줄어들어 깜빡이는 것처럼 보였다(EOLLA-287).
        let posing = CGFloat(now - poseAt) / 0.24
        var squash = posing > 0 && posing < 1 ? 1 - sin(posing * .pi) * 0.06 : 1
        squash *= plopSquash(now)
        if let touchdown {
            let landing = CGFloat(now - touchdown.at) / 0.22
            if landing > 0, landing < 1 { squash = min(squash, 1 - sin(landing * .pi) * touchdown.depth) }
        }
        // 진자처럼 좌우로 흔들리는 움직임은 넣었다가 부자연스럽다는 사용자 의견으로 뺐다. 들면 그 자리에서 들려 올라가기만 한다.
        let settleSwap = exp(-dt / 0.09)
        swapOffset = SCNVector3(swapOffset.x * settleSwap, swapOffset.y * settleSwap, 0)
        if abs(swapOffset.x) + abs(swapOffset.y) < 0.01 { swapOffset = SCNVector3Zero }
        Self.place(sway, at: SCNVector3(swapOffset.x + walkNudge, raise + lift + swapOffset.y, 0))
        let heart = 1 + 0.045 * Self.beat(now - heartAt)
        Self.resize(sway, to: SCNVector3((1 + (1 - squash) * 0.5) * heart, squash * heart, (1 + (1 - squash) * 0.5) * heart))
        if Self.dropRequested, roams {
            Self.dropRequested = false
            dropTail(side: Bool.random() ? 1 : -1)
        }
        applyTail(now)
        stepFrill(now, dt: dt)

        // 먹이 연출은 방향과 자세를 직접 정한다. 끝나면 그 방향에서 이어 간다.
        let turnWeight = morphTurnWeight(now)
        // 지난 프레임에 앉은 자세(sitPose)를 맞추지 않았으면 이번에는 지금 각도에서 이어 간다.
        let resume = !sitPosing
        sitPosing = false
        guard !busy else {
            // 떨어지던 중에 먹기 시작하면 남은 높이는 평소처럼 천천히 내린다.
            drop = nil
            yaw = turn.eulerAngles.y
            yawSpeed = 0
            stepShuffle(0, dt: dt)
            // 음식 쪽으로 돌아설 때도 앉은 꼬리를 먼저 몸 뒤로 넘긴 뒤 거울상을 바꾼다.
            // 바로 바꾸면 옆으로 뻗은 꼬리가 한 프레임에 반대쪽으로 튀었다(2026-12-09 측정). 몸은 동작이 돌리므로 붙잡지 않는다.
            mirrorForYaw(dt: dt, want: mealFacing ?? yaw, holds: false)
            if gull == nil, let glance = mealGlance, let head = parts["head"] {
                let x = min(1, CGFloat(now - glance.at) / 0.18), e = x * x * (3 - 2 * x)
                let y = glance.from.y + (glance.to - glance.from.y) * e
                head.eulerAngles = SCNVector3(glance.from.x * (1 - e), y * mirrorSide, glance.from.z * (1 - e) * mirrorSide)
            }
            stepMorph(now)
            tuckTail()
            stepLids(now)
            // 자다 깨며 켜는 기지개(startMeal)의 팔. 먹이 연출은 팔을 쓰지 않는다. 다 켜면 stepRest가 기지개를 지운다.
            // 먹이를 받아 끊긴 기지개의 팔은 restPose가 내린다.
            var puff: CGFloat = 1
            if gull != nil {
                // 갈매기는 먹는 동안의 자세도 PetGull이 만든다. 연출은 몸을 돌리고 때를 맞추기만 한다.
                var aim = mealFacing ?? yaw
                puff = stepGull(now, t: t, dt: dt, busy: true, wantYaw: &aim)
            } else if aloft {
                // 좋아하는 간식을 먹은 참새는 제자리에서 퍼덕인다(startMeal).
                poseAir(t, dt: dt)
            } else if keyFlies {
                if keyToddles { puff = stepGulp(now) }
                // 독수리는 좋아하는 간식을 먹고도 이렇게 두 날개를 활짝 폈다 접는다.
                let reach = stretchReach(now)
                for side in [-1, 1] as [CGFloat] { poseWing(side, open: 0.9 * reach, flap: 0.8 * reach, twist: keyStruts ? 1.1 * reach : 0) }
            } else if stretchAt != nil, stretchCut == nil {
                let reach = stretchReach(now)
                if let arm = parts["armL"], !arm.hasActions { arm.eulerAngles.z = -0.45 * reach }
                if let arm = parts["armR"], !arm.hasActions { arm.eulerAngles.z = 0.45 * reach }
            }
            stepRest(now, dt: dt, puff: puff)
            carryPose(now, dt: dt, by: aloft ? .air : .meal)
            placeShadow(height: raise + CGFloat(bounce.position.y) + CGFloat(gull?.pose.leap ?? 0), hidden: false, faint: false, dt: dt)
            stepSway(dt: dt)
            return
        }

        var wantYaw = restYaw(key)
        var height = raise + lift
        // 털을 부풀린 정도(버릇 puff). 숨쉬기 노드(bounce)의 크기에 곱한다.
        var puff: CGFloat = 1
        let legs = Self.legs
        // 대각선 짝(앞 왼발과 뒤 오른발, 앞 오른발과 뒤 왼발)이 함께 움직인다.
        func pair(_ index: Int) -> CGFloat { index == 0 || index == 3 ? 0 : .pi }
        func outward(_ index: Int) -> CGFloat { index % 2 == 1 ? 1 : -1 }
        let stand = Self.stand
        // 세운 동안(놓아 눕히는 동안 포함)은 머리를 몸통에 붙여 옮기고, 그 밖에는 제자리에 둔다.
        if walkModel, gull == nil, let head = parts["head"], let base = basePositions["head"] {
            let amount = upright || dropping ? rise : 0
            head.position = SCNVector3(base.x, base.y + neck.y * amount, base.z + neck.z * amount)
        }
        // 걷거나 들리거나 날거나 잠 모델로 바뀌면 버릇을 바로 끝낸다. 그때는 다른 자세나 새 모델이 몸을 맡는다.
        // 쓰다듬기, 맥북, 졸기로 끊길 때는 sitPose가 0.25초에 걸쳐 거둔다.
        if walkModel || held || keyIsSleep || aloft {
            nextAct = nil
            if quirk != nil { endQuirk(abrupt: !aloft) }
            // 새는 기지개도 거둔다. 두면 뛰거나 나는 동안에도 몸이 위로 늘어난 채였다.
            if keyFlies, stretchAt != nil, stretchCut == nil { stretchCut = now }
        }
        if key == "egg" {
            // 알은 방향을 바꾸지 않는다. 쓰다듬으면 하트만 떠오른다.
            if livePetting { floatHeart(now) }
        } else if gull != nil {
            // 갈매기는 서고, 걷고, 날고, 자는 자세를 모두 한곳에서 만든다(PetGull).
            puff = stepGull(now, t: t, dt: dt, busy: false, wantYaw: &wantYaw)
        } else if aloft {
            // 새가 떠 있거나 막 내려앉았다. 높이와 몸가짐은 stepAir가 정했고, 여기서는 바라보는 쪽만 정한다.
            if held && keyStruts {
                // 독수리는 들려도 버둥거리지 않는다. 느긋하게 날개를 저으며 흥 하고 딴 데를 본다. 끌면 그쪽으로 몸을 돌려 기울인다.
                wantYaw = restYaw(key) * 0.35 * (1 - abs(drift)) + drift * 1.1 + sin(t * 1.2) * 0.05
                poseAir(t, dt: dt, roll: sin(t * 1.3) * 0.03 - drift * mirrorSide * 0.2, look: SCNVector3(-0.05, 0.4 * (1 - abs(drift)), 0))
            } else if held && keyToddles {
                // 올빼미는 큰 날개를 천천히 저어 몸이 좌우로 흔들려도, 얼굴은 반듯하게 두고 이쪽저쪽 멀뚱멀뚱 바라본다. 끌면 다른 새처럼 그쪽으로 몸을 돌려 기울인다.
                let fuss = heldFuss(now)
                flail += dt * (0.55 + 0.45 * fuss)
                wantYaw = restYaw(key) * 0.35 * (1 - abs(drift)) + drift * 1.1 + sin(t * 2.5) * 0.08
                poseAir(t, dt: dt, roll: (sin(t * 2.2) * 0.08 - drift * 0.28) * mirrorSide, kick: 0.4 * fuss, look: SCNVector3(0.04, sin(t * 0.9) * 0.3 * mirrorSide, sin(t * 0.6) * 0.12 * mirrorSide))
            } else if held {
                // 들면 손끝에서 날갯짓한다. 앞을 보며 두 날개를 다 보이고, 끌면 그쪽으로 몸을 돌려 기울인다. 처음 1초는 놀라 다리를 버둥거린다.
                let fuss = heldFuss(now)
                flail += dt * (0.55 + 0.45 * fuss)
                wantYaw = restYaw(key) * 0.35 * (1 - abs(drift)) + drift * 1.1 + sin(t * 2.5) * 0.08
                poseAir(t, dt: dt, roll: sin(t * 3) * 0.04 - drift * mirrorSide * 0.22, kick: 0.4 * fuss, look: SCNVector3(0.06, 0, sin(t * 3 + 1) * 0.06))
            } else {
                // 반가워 퍼덕일 때는 거의 앞을 보고, 다른 일로 내려앉을 때는 앉아서 볼 쪽으로 돌아선다.
                let seat = facing * CGFloat(Self.model(Self.baseID(key))?.yaw ?? 0.5)
                wantYaw = running ? walkYaw() : flutter != nil ? seat * 0.3 : seat
                if keyStruts {
                    // 독수리는 미끄러지는 동안 몸을 조금 앞쪽으로 돌려 두 날개를 다 보이고, 먼 쪽 날개를 살짝 든다. 고개도 화면 쪽으로 돌려 얼굴이 숨지 않게 한다.
                    let soar = max(0, min(1, air.pitch / 0.6)) * max(0, 1 - air.reach)
                    if running { wantYaw *= 1 - 0.18 * soar }
                    poseAir(t, dt: dt, roll: 0.15 * soar, look: SCNVector3(0, -0.3 * soar, 0))
                } else if keyToddles {
                    // 올빼미는 날개를 젓지 않고 미끄러질 때 보는 사람 쪽 날개를 낮추며 몸을 기울인다. 반듯하면 편 날개가 옆에서 막대 한 줄로 보였다.
                    // 고개는 보는 사람 쪽으로 조금 돌려 얼굴을 보여 주고, 반가워 퍼덕일 때는 갸웃한다.
                    let bank = trip != nil ? 0.42 * max(0, min(1, (0.7 - air.reach) / 0.4)) * min(1, raise / 2) : 0
                    poseAir(t, dt: dt, roll: bank, look: trip != nil ? SCNVector3(0, -0.35, 0) : flutter != nil && raise > 0.3 ? SCNVector3(0, 0, 0.14) : SCNVector3Zero)
                } else {
                    poseAir(t, dt: dt)
                }
            }
        } else if hanging || dropping {
            // 목덜미를 잡힌 것처럼: 머리는 위, 몸은 아래로 늘어진다. 앞발은 위로 허우적, 뒷발은 아래로 버둥거린다.
            // 처음 1초는 크게 버둥대고, 2.5초까지 차츰 체념한 듯 작고 느려진다(fuss).
            // 놓으면 세웠던 몸을 앞으로 눕히며 떨어진다. 눕힌 만큼(rise) 다리 자세와 버둥거림을 줄여 네 발을 펴고 내려앉는다.
            // 들렸을 때와 같은 식이라 놓는 순간에도 다리와 꼬리가 하던 움직임을 그대로 이어 간다(EOLLA-303).
            let fuss = max(0.25, min(1, 1 - CGFloat(now - heldAt - 1) / 1.5))
            let pose = hanging ? 1 : rise
            let kick = fuss * pose
            flail += dt * (0.55 + 0.45 * kick)
            wantYaw = facing * (0.15 + sin(t * 2.5) * 0.04 * kick)
            // 좌우로 흔드는 각도에는 거울상의 쪽(mirrorSide)을 곱한다. 화면 가운데를 지나 거울상이 바뀌어도 기울던 몸, 젓던 다리와 꼬리가
            // 화면에서 하던 쪽으로 이어진다. 전에는 한 프레임에 모두 반대쪽으로 바뀌었다(EOLLA-388).
            let side = mirrorSide
            body.eulerAngles = SCNVector3(stand * rise, 0, sin(flail * 9) * 0.05 * kick * side)
            parts["head"]?.eulerAngles = SCNVector3(Self.headTurn * rise, 0, sin(flail * 9 + 1) * 0.05 * kick * side)
            // 들림 전용 자세(-hold)는 앞발을 가슴 앞으로 살짝 내밀고 작게 허우적인다. 위로 세우고 바깥으로 벌리면
            // 좁힌 몸통에서 어깨가 떨어져 앞다리가 끊긴 토막처럼 보였다(2026-11-22, 사용자 점검).
            let hold = key.hasSuffix("-hold")
            for (index, name) in legs.enumerated() {
                let front = index < 2
                let phase: CGFloat = index % 2 == 1 ? .pi : 0
                let lift = hold ? (-0.55 - (1 - fuss) * 0.2) * pose + sin(flail * 16 + phase) * 0.3 * kick * side : stand * pose + sin(flail * 16 + phase) * 0.55 * kick * side
                parts[name]?.eulerAngles = SCNVector3(front ? lift : -stand * pose + sin(flail * 13 + phase) * 0.6 * kick * side, 0, outward(index) * (front ? (hold ? 0.12 : 0.5) : 0.25) * pose)
            }
            parts["tail"]?.eulerAngles.y = sin(flail * 7) * 0.35 * kick * side
            // 눈은 뜬 채 평소처럼 깜빡인다. 1.6초마다 질끈 감던 것은 눈 뜬 얼굴이 더 귀엽다는 의견으로 뺐다(2026-11-22, 사용자 결정).
        } else if held && swimmer && walkModel {
            // 바다거북과 물범을 들면 물속처럼 지느러미를 빠르게 저으며 버둥거린다. 몸은 수평 그대로 살짝 흔들린다.
            wantYaw = restYaw(key) * 0.4 + sin(t * 2.5) * 0.1
            // 물범은 화면 가운데를 지나면 거울상으로 바뀐다. 위와 같이 흔들던 쪽을 잇는다(거북은 뒤집지 않아 늘 1이다).
            let side = mirrorSide
            body.eulerAngles = SCNVector3(-0.08, 0, sin(t * 6) * 0.06 * side)
            for (index, name) in legs.enumerated() {
                let front = index < 2, phase: CGFloat = index % 2 == 1 ? .pi : 0
                parts[name]?.eulerAngles = SCNVector3(0, sin(t * (front ? 11 : 9) + phase) * (front ? 0.35 : 0.25), outward(index) * (front ? 0.25 + sin(t * 11 + phase) * 0.45 * side : 0.1))
            }
            parts["head"]?.eulerAngles = SCNVector3(-0.1, 0, sin(t * 6 + 1) * 0.05 * side)
        } else if held && shelled && walkModel {
            // 육지거북을 들면 몸은 수평 그대로 두고 네 다리를 앞뒤로 허우적거린다(바다거북과 같은 박자, 다리는 걷듯이 젓는다).
            wantYaw = restYaw(key) * 0.4 + sin(t * 2.5) * 0.1
            body.eulerAngles = SCNVector3(-0.06, 0, sin(t * 6) * 0.05)
            for (index, name) in legs.enumerated() {
                let phase: CGFloat = index == 0 || index == 3 ? 0 : .pi
                parts[name]?.eulerAngles = SCNVector3(sin(t * 12 + phase) * 0.5, 0, outward(index) * 0.2)
            }
            parts["head"]?.eulerAngles = SCNVector3(-0.1, 0, sin(t * 6 + 1) * 0.05)
        } else if held {
            // 네 발 모델이 없는 모습: 앉은 채 팔과 꼬리를 버둥거린다.
            wantYaw = restYaw(key) * 0.4 + sin(t * 2.5) * 0.1
            parts["armL"]?.eulerAngles.z = -(0.9 + sin(t * 17) * 0.45)
            parts["armR"]?.eulerAngles.z = 0.9 + sin(t * 17 + 2) * 0.45
            parts["tail"]?.eulerAngles.y = sin(t * 7) * 0.35
        } else if walkModel && swimmer && keyUndulates {
            // 기어가기(물범): 배를 바닥에 대고 애벌레처럼 출렁이며 간다. 가슴을 들 때 앞지느러미로 바닥을 뒤로 밀고, 내려놓을 때 지느러미를 앞으로 가져온다.
            // 떠서 헤엄치면 다리 없는 몸이 떠다녀 유령처럼 보였다(사용자 의견, 2026-12-16). 몸은 발 쪽(가슴)을 들며 꼬리 쪽을 축으로 까딱이고, 머리는 앞을 계속 본다.
            gait += (1 - gait) * min(1, dt * 3)
            stride += dt * (running ? 9 : 5.5) * (0.5 + 0.5 * gait)
            wantYaw = walkYaw()
            // 가슴을 쉬지 않고 들었다 내리되 내려놓은 쪽에 조금 더 머문다(pow). 머리는 몸보다 늦게 따라와 출렁임이 이어져 보인다.
            // 전에는 걸음의 절반 동안 가슴을 내려놓은 채 멈춰, 그동안 몸이 굳은 채 26pt(달릴 때 37pt) 미끄러졌다(EOLLA-363 측정).
            let hump = pow((1 + sin(stride)) / 2, 1.6)
            for (index, name) in legs.enumerated() where index < 2 {
                parts[name]?.eulerAngles = SCNVector3((0.1 + sin(stride + 0.5) * 0.4) * gait, 0, outward(index) * hump * 0.12 * gait)
            }
            parts["tail"]?.eulerAngles = SCNVector3(sin(stride + .pi) * 0.14 * gait, sin(stride * 0.5) * 0.18 * gait, 0)
            body.position.y = hump * 0.9 * gait
            body.eulerAngles.x = -hump * 0.11 * gait
            body.eulerAngles.z = sin(stride * 0.5) * 0.035 * gait
            parts["head"]?.eulerAngles = SCNVector3((max(0, sin(stride - 0.7)) * 0.09 - 0.02) * gait, sin(stride * 0.5 - 0.5) * 0.09 * gait, 0)
            height += body.position.y
        } else if walkModel && swimmer {
            // 헤엄(바다거북): 바닥에서 두 칸쯤 떠올라 위아래로 둥실거리고, 앞 지느러미를 크게 천천히 위아래로 저으며 뒤로 민다.
            // 뒤 지느러미는 작게 방향을 잡는다. 달릴 때(walking ±2)는 같은 동작을 빠르게 한다.
            gait += (1 - gait) * min(1, dt * 3)
            stride += dt * (running ? 7.5 : 4.2) * (0.5 + 0.5 * gait)
            wantYaw = walkYaw()
            for (index, name) in legs.enumerated() {
                if index < 2 {
                    // 위로 들었다가(z) 내리며 뒤로 민다(y). 바다거북은 양쪽 앞 지느러미를 함께 젓는다.
                    // 크게 들면 그늘진 지느러미 밑면이 등딱지 옆에 검은 판처럼 보여서 0.55에서 0.38로 줄였다(EOLLA-342).
                    parts[name]?.eulerAngles = SCNVector3(0, -outward(index) * cos(stride) * 0.35 * gait, outward(index) * sin(stride) * 0.38 * gait)
                } else {
                    parts[name]?.eulerAngles = SCNVector3(0, outward(index) * sin(stride * 0.5) * 0.2 * gait, outward(index) * 0.08 * gait)
                }
            }
            // 지느러미를 내려 밀 때 몸이 조금 솟고, 들 때 가라앉는다. 코끝을 살짝 든다.
            body.position.y = (2.6 + sin(stride - 0.6) * 0.4) * gait
            body.eulerAngles.x = -0.07 * gait
            body.eulerAngles.y = 0
            body.eulerAngles.z = sin(stride * 0.5) * 0.03 * gait
            parts["head"]?.eulerAngles = SCNVector3(sin(stride - 0.6) * 0.03 * gait, 0, 0)
            parts["tail"]?.eulerAngles.y = sin(stride * 0.5) * 0.3 * gait
            height += body.position.y
        } else if walkModel && keyHops {
            // 콩콩 뛰기(참새): 발을 번갈아 내딛지 않고 두 발을 모아 뛴다. 한 번 뛰는 동안 앞부분(ground)은 발을 붙인 채 웅크렸다 펴고, 나머지는 포물선으로 난다.
            // 창은 고르게 가므로 그대로 두면 내려앉은 발이 바닥에서 미끄러진다. 발을 붙인 동안 창이 가는 거리(slip)의 60%는 몸을 창보다 뒤에 두고,
            // 나머지는 다리를 뒤로 보내 발을 제자리에 붙여 둔다. 나는 동안 그만큼 앞질러 가서, 멈췄다가 톡 튀어 나가는 참새 걸음이 된다.
            // 서너 번 뛰면 멈춰서 두리번거린다(stridePace가 0). 하던 뜀은 마저 뛰고 내려앉아 멈춘다. 먹이로 가거나 시무룩하면 천천히 낮게 뛴다.
            // 그만 걸으라고 했을 때도(liveWalking이 0) 하던 뜀은 마저 뛴다. 내려앉으면 미뤄 둔 갱신이 앉힌다(update).
            let slow = mealWalking || sulky, paused = !mealWalking && (stridePace == 0 || liveWalking == 0)
            // 창이 가는 빠르기(초당 칸)와 초당 뛰는 횟수.
            let speed: CGFloat = slow ? 5.4 : 9, rate: CGFloat = slow ? 2.6 : 3.3, cycle = 2 * CGFloat.pi
            if !paused {
                glance = SCNVector3Zero
                stride += dt * cycle * rate * (0.5 + 0.5 * gait) * (mealWalking ? 1 : stridePace)
            } else if stride > 0 {
                let landing = (stride / cycle).rounded(.up) * cycle
                stride += dt * cycle * rate
                if stride >= landing {
                    // 콕 멈춘 뒤에는 고개를 홱 돌려 갸웃한다. 다음 뜀은 처음(0)부터 다시 센다.
                    stride = 0
                    glance = SCNVector3(.random(in: -0.12...0.05), (Bool.random() ? 1 : -1) * .random(in: 0.25...0.5), (Bool.random() ? 1 : -1) * .random(in: 0.08...0.22))
                }
            }
            gait += ((paused && stride == 0 ? 0 : 1) - gait) * min(1, dt * 7)
            // 날다 내려앉거나 하던 뜀을 마치고 앉기를 기다리는 한 프레임(landingUpdate)에는 돌지 않는다. 마지막에 걷던 쪽으로 몸이 홱 돌았다 돌아왔다.
            wantYaw = landingUpdate != nil && stride == 0 ? yaw : walkYaw()
            let ground: CGFloat = 0.36
            let u = (stride / cycle).truncatingRemainder(dividingBy: 1)
            let landed = u < ground
            let x = landed ? u / ground : (u - ground) / (1 - ground), ease = Self.smoothstep(x)
            let arc = landed ? 0 : 4 * x * (1 - x), bend = landed ? sin(x * .pi) : 0
            let slip = speed / rate * ground * (landed ? 0.5 - x : ease - 0.5) * gait
            let leg = max(1, CGFloat(basePositions["legBL"]?.y ?? 2))
            let dip = bend * leg * 0.18 * gait
            // 차고 오를 때 앞을 들고, 내려앉을 때 앞을 숙인다. 고개는 그만큼 되돌려 앞을 계속 본다.
            let pitch = (landed ? 0.1 - 0.24 * ease : -0.14 + 0.24 * ease) * gait
            let hip = hipShift(pitch)
            body.position.y = arc * (slow ? 1.1 : 1.6) * gait - dip + hip.y
            body.position.z = slip * 0.6 + hip.z
            body.eulerAngles = SCNVector3(pitch, 0, 0)
            for (index, name) in legs.enumerated() where index >= 2 {
                guard let node = parts[name] else { continue }
                node.eulerAngles = SCNVector3(-slip * 0.4 / leg + arc * 0.5 * gait - pitch, 0, 0)
                node.scale = SCNVector3(1, (leg - dip) / leg, 1)
            }
            // 날개는 뛰는 동안 살짝 들리고, 꼬리는 내려앉을 때 까딱 든다.
            for side in [-1, 1] as [CGFloat] { poseWing(side, open: arc * 0.16 * gait) }
            if let tail = parts["tail"] {
                tail.eulerAngles = SCNVector3((bend * 0.22 - arc * 0.1) * gait, 0, 0)
                Self.resize(tail, to: SCNVector3(1, 1, 1))
            }
            if let head = parts["head"] {
                if keeper != .hop { airHead = head.eulerAngles }
                airHead = Self.approach(airHead, SCNVector3(-pitch * 0.8 + glance.x, glance.y, glance.z), rate: (24, 24, 24), dt: dt)
                head.eulerAngles = airHead
            }
            height += max(0, body.position.y)
        } else if walkModel && keyStruts {
            wantYaw = walkYaw()
            strut(now, dt: dt)
        } else if walkModel && keyToddles {
            // 날다 내려앉아 앉기를 기다리는 한 프레임(landingUpdate)에는 돌지 않는다.
            wantYaw = landingUpdate != nil ? yaw : walkYaw()
            toddle(now, dt: dt)
            height += max(0, body.position.y)
        } else if walkModel {
            gait += (1 - gait) * min(1, dt * 7)
            body.eulerAngles.z = 0
            let feet = footing()
            if running {
                // 다다다 달린다. 발이 빨라지고 몸이 통통 튀며 뒤로 흔적이 날린다.
                stride += dt * feet.rate * stridePace
                wantYaw = walkYaw(0.2)
                for (index, name) in legs.enumerated() {
                    parts[name]?.eulerAngles = SCNVector3(sin(stride + pair(index)) * feet.swing[index] * gait, 0, outward(index) * 0.2 * gait)
                }
                body.eulerAngles.x = sin(stride * 2) * 0.04 * gait
                body.eulerAngles.y = 0
                body.position.y = abs(sin(stride)) * 0.6 * gait
                parts["tail"]?.eulerAngles.y = -sin(stride) * 0.25 * gait
                parts["head"]?.eulerAngles = SCNVector3Zero
                // 옆으로 날리는 흔적이라 방향을 정했을 때(보물상자)는 남기지 않는다. 먼지는 부르는 쪽이 그린다.
                if heading == nil, now >= nextTrail {
                    nextTrail = now + 0.07
                    trail()
                }
            } else {
                // 걸음새는 종족마다 다르다(2026-11-22 사용자 결정). 첫 발부터 시작해 걸음이 점점 커진다.
                // 1. 도마뱀: 다리를 옆으로 벌리고 걸음마다 몸과 꼬리를 좌우로 비튼다.
                // 2. 고양이: 몸을 수평으로 두고 사뿐사뿐 딛는다. 몸을 비틀지 않고 꼬리는 거의 흔들지 않는다.
                // 3. 강아지: 걸음마다 통통 튀고 꼬리를 빠르게 흔든다.
                // 발 박자와 다리 각도는 다리 길이와 걷는 속도로 정한다(footing).
                let cat = key.hasPrefix("cat-"), dog = key.hasPrefix("dog-")
                stride += dt * feet.rate * (0.5 + 0.5 * gait) * (mealWalking ? 1 : stridePace)
                wantYaw = walkYaw()
                for (index, name) in legs.enumerated() {
                    parts[name]?.eulerAngles = SCNVector3(sin(stride + pair(index)) * feet.swing[index] * gait, 0, outward(index) * (cat || dog ? 0.1 : 0.3) * gait)
                }
                body.eulerAngles.x = 0
                body.eulerAngles.y = sin(stride) * walkTwist * gait
                body.position.y = (dog ? abs(sin(stride)) * 0.5 : (1 - cos(stride * 2)) / 2 * (cat ? 0.12 : 0.4)) * gait
                // 강아지 꼬리는 걸음이 아니라 시간으로 흔들어 걸음 박자(mirrorForYaw)로 이어지지 않는다. 거울상의 쪽을 곱해야 돌아서며 정면을 지날 때
                // 흔들던 꼬리가 반대쪽으로 튀지 않는다(EOLLA-389).
                parts["tail"]?.eulerAngles.y = (dog && !sulky ? sin(t * 18) * 0.35 * mirrorSide : -sin(stride) * (cat ? 0.08 : 0.35)) * gait
                // 고개를 숙이면 뒤통수가 들려 목이 몸통에서 떨어져 보인다. 걸음에 맞춰 아주 조금만 끄덕인다.
                parts["head"]?.eulerAngles = SCNVector3(sin(stride * 2) * 0.02 * gait, 0, 0)
            }
            height += body.position.y
        } else if keyIsSleep {
            // 자는 동안은 대부분 그대로 두고, 20에서 60초마다 꼬리 끝을 까딱이거나 몸을 살짝 뒤척인다(2026-11-22 사용자 결정).
            // 쓰다듬으면 자면서도 하트가 떠오른다.
            if livePetting { floatHeart(now) }
            if key.hasPrefix("turtle-") {
                // 거북은 등딱지 속에서 자며 천천히 좌우로 흔들거린다(사용자 의견, 2026-12-17). 꼬리가 안 보여 뒤척이기 대신 이것만 한다.
                // 깬 뒤 앉은 자세가 몸 기울기를 다시 쓰도록 마지막으로 쓴 값을 비운다.
                body.eulerAngles = SCNVector3(sin(t * 0.7) * 0.015, 0, sin(t * 1.2) * 0.05)
                tiltWritten = SCNVector3(9, 9, 9)
            } else if liveMood == .asleep {
                if twitchAt == 0 { twitchAt = now + .random(in: 20...60) }
                if now >= twitchAt {
                    twitchAt = now + .random(in: 20...60)
                    boost(1.6)
                    if Bool.random() {
                        parts["tail"]?.runAction(.sequence([.rotateBy(x: 0, y: 0.18, z: 0, duration: 0.15), .rotateBy(x: 0, y: -0.18, z: 0, duration: 0.25)]), forKey: "twitch")
                    } else {
                        let shift = SCNAction.sequence([.rotateBy(x: 0, y: 0, z: 0.05, duration: 0.5), .wait(duration: 0.3), .rotateBy(x: 0, y: 0, z: -0.05, duration: 0.7)])
                        shift.timingMode = .easeInEaseOut
                        body.runAction(shift, forKey: "twitch")
                    }
                }
            }
        } else {
            // 앉은 몸(졸 때 포함). 시선, 쓰다듬기, 맥북, 버릇, 기지개를 한데 섞어 맞춘다(sitPose).
            puff = sitPose(now, t: t, dt: dt, dozing: asleep, resume: resume, wantYaw: &wantYaw)
            // 맥북에 뛰어오르는 독수리. 자판에 올라선 높이는 그림자가 맥북에 지므로 세지 않는다.
            height += max(0, tread.height - tread.top)
        }
        if !sitPosing { petRamp = 0; nodAt = -10; yawnAt = -10; nodLean = (0, 0) }
        if upright || dropping { body.position.y = 0 }
        stepLids(now)
        applyDroop()
        stepTears(now, walking: walkModel)
        // 발을 짚은 뒤에 방향을 바꾼다. 첫 프레임부터 빠르게 돌아서면 발이 미끄러져 보인다.
        // 손으로 돌려 본 동안은 스스로 둘러보며 몸을 돌리지 않는다. 끄는 손과 다른 쪽으로 돌면 손에 붙어 있지 않은 것처럼 보였다(EOLLA-291).
        // 막 내려앉은 갈매기는 다음 프레임에 앉은 모델이나 잠 모델로 바뀐다(landingUpdate). 그때까지 남은 걷기 모델 때문에 걷던 쪽으로 한 프레임 툭 돌아섰다.
        if gull != nil, !aloft, landingUpdate != nil { wantYaw = yaw }
        stepTurn(now, to: wantYaw, dt: dt, weight: turnWeight)
        if boostUntil > 0, now > boostUntil { boostUntil = 0; refreshFrameRate() }
        let follow = min(1, dt * 5)
        leanNow = CGPoint(x: leanNow.x + (lean.x - leanNow.x) * follow, y: leanNow.y + (lean.y - leanNow.y) * follow)
        stepSpin(now, dt: dt)
        turn.eulerAngles.y = yaw + leanNow.x * 0.45 + spin
        if lean != .zero || leanNow != .zero {
            turn.eulerAngles.x = 0.22 + leanNow.y * 0.18
        } else if mealID == nil, !held {
            // 옆으로 걸을 때는 앞으로 덜 숙여 등 윗면이 덜 보이게 한다. 0.22 그대로면 옆면과 등이 함께 보여 위아래로 두꺼워 보였다(사용자 피드백, 2026-11-20).
            // 놓아 떨어지는 몸은 곧 앉으므로 몸을 다 눕히는 동안 앉은 기울기로 옮긴다. 다 눕히는 순간 앉은 기울기에 닿아야 앉은 모델의 바닥이
            // 놓을 때 측정한 바닥(sittingFloor)과 같다. 걷다 들었을 때 덜 옮긴 채 앉은 모델로 이으면 몸이 1px쯤 떴다가 내려앉았다(EOLLA-303 측정).
            if dropping, let fall = drop {
                let x = min(1, CGFloat(now - fall.at) / fall.turnover)
                turn.eulerAngles.x = fall.tilt + (0.22 - fall.tilt) * x * x * (3 - 2 * x)
            } else {
                let tilt = walkModel ? Self.walkTilt : 0.22
                if abs(turn.eulerAngles.x - tilt) > 0.001 { turn.eulerAngles.x += (tilt - turn.eulerAngles.x) * min(1, dt * 6) }
            }
        }
        let mirrored = turn.scale.x
        if !spinActive { mirrorForYaw(dt: dt, want: wantYaw) }
        // 이 프레임의 걷거나 들린 자세는 벌써 바꾸기 전 쪽으로 맞췄다. 여기서 같이 바꾸지 않으면 비튼 몸과 꼬리가 한 프레임 반대로 보이고,
        // 도마뱀이 쓴 산타 모자의 끝이 그 바람에 튀었다(EOLLA-385).
        // 새는 mirrorForYaw가 이미 바꿨다(mirrorBird).
        if turn.scale.x != mirrored, walkModel, !keyFlies { strideOver() }
        // 꼬리를 넘기는 정도(tuck)가 정해진 뒤에 자세 이어 주기를 옮긴다. 꼬리 이어 주기가 그 각도를 같이 쓴다.
        stepMorph(now)
        tuckTail()
        // 놓아 떨어지는 몸은 부위를 다 옮긴 뒤에 바닥을 뚫지 않게 높이를 맞춘다.
        height += settleDrop(now, dt: dt)
        stepRest(now, dt: dt, puff: puff)
        height += CGFloat(bounce.position.y) + carryPose(now, dt: dt, by: aloft ? .air : walkModel ? .hop : .sit)
        placeShadow(height: max(0, height), hidden: false, faint: held, dt: dt)
        // 몸과 고개를 모두 옮긴 뒤에 치장의 흔들리는 마디를 따라오게 한다.
        stepSway(dt: dt)
    }

    // 바라볼 쪽으로 몸을 돌린다. 앉아서 돌아볼 때는 천천히 돌기 시작해 가운데서 빨라지고 천천히 멈추며,
    // 0.2라디안 돌 때마다 엉덩이를 한 번 살짝 들썩여 자리를 옮겨 앉는다. 전에는 첫 프레임이 가장 빨라 회전판 위의 인형처럼 휙 돌았다(EOLLA-366).
    // 걷기, 들림, 잠은 전처럼 바로 돌기 시작한다. 그때의 빠르기를 이어받아 앉으므로 앉는 순간 도는 빠르기가 끊기지 않는다.
    // 새는 앉은 몸과 뛰는 몸이 같아 언제나 붙었다 잦아들며 돈다. 참새는 돌아앉을 때 들썩이는 대신 콩 뛰고(attention), 그동안과 나는 동안은 더 빨리 돈다.
    // 독수리는 서두르지 않고 천천히 돌아선다. 앉아서는 두 발을 번갈아 떼며(sitPose의 waddle) 가장 느리게 돈다. 갈매기는 그 사이의 빠르기로 발을 동동 구르며 돈다(PetGull).
    // 올빼미는 돌아앉을 때 고개가 먼저 돌아간 뒤에 몸이 천천히 따라간다(shuffleAt).
    private func stepTurn(_ now: CFTimeInterval, to want: CGFloat, dt: CGFloat, weight: CGFloat) {
        var hopping: CGFloat = 0
        if spinActive || dt <= 0 {
            yawSpeed = 0
        } else if keyFlies {
            let time: CGFloat = switch keyFlight {
            case .sparrow: aloft ? 0.13 : now - hopAt < 0.32 ? 0.085 : 0.2
            case .eagle: aloft || keyIsWalk ? 0.26 : 0.36
            case .gull: aloft ? 0.2 : keyIsWalk ? 0.17 : 0.24
            case .owl: aloft ? 0.18 : keyIsWalk ? 0.17 : 1 / (0.6 + 4.6 * Self.smoothstep(CGFloat(now - shuffleAt) / 0.55))
            }
            if weight > 0.01 { Self.follow(&yaw, to: want, velocity: &yawSpeed, time: time / weight, dt: dt) }
        } else if sitPosing {
            let before = yaw
            Self.follow(&yaw, to: want, velocity: &yawSpeed, time: 0.26, dt: dt * weight)
            // 조금 고쳐 앉는 정도(시선이 조금 바뀔 때)로는 들썩이지 않는다. 자세를 잇는 동안도 들썩이지 않는다.
            if morphTracks.isEmpty { hopping = Self.smoothstep((abs(yawSpeed) * weight - 0.2) / 0.5) }
            shuffled += abs(yaw - before)
        } else {
            let step = (want - yaw) * min(1, dt * 6) * weight
            yaw += step
            yawSpeed = step / dt
        }
        stepShuffle(hopping, dt: dt)
    }

    // 돌아앉을 때의 들썩임. 꼬리를 넘기느라 도는 것이 멈추거나(mirrorForYaw) 먹이를 받아도 들린 몸이 한 프레임에 내려앉지 않게 세기를 이어 옮긴다.
    private func stepShuffle(_ hopping: CGFloat, dt: CGFloat) {
        shuffling = Self.approach(shuffling, hopping, dt: dt, tau: 0.05)
        if shuffling < 0.01, hopping == 0 { shuffling = 0; shuffled = 0 }
        shuffle = abs(sin(shuffled / 0.2 * .pi)) * 0.4 * shuffling
    }

    // 지금 보이는 몸(이어 주는 앞 부위 포함)의 가장 낮은 곳과 다 앉았을 때의 가장 낮은 곳(바닥). 둘 다 sway 좌표다.
    // 꼬리는 뺀다. 이어 주는 동안 꼬리 끝이 잠깐 바닥 아래로 지나가도 몸 전체를 들어 올리지 않는다.
    private func dropReach() -> (low: CGFloat, floor: CGFloat) {
        var nodes = parts
        for (index, track) in morphTracks.enumerated() where track.pivot == nil && track.sweep == nil { nodes["morph-\(index)"] = track.node }
        return (Self.bounds(of: nodes, relativeTo: sway, excludingTail: true).minY, worldBounds(excludingTail: true, settled: true).minY)
    }

    // 다 앉았을 때 몸의 가장 낮은 곳(sway 좌표, 꼬리 제외). 놓는 순간 앉은 모델을 화면에 붙이지 않고 세워 측정한다.
    // 들어 올리기 전 모습(걷기 모델)으로 측정하면 바닥이 3에서 6px 높게 나와, 다 눕힌 뒤 한 번 더 떨어졌다(EOLLA-303 측정).
    // 뛰어오르는 중이거나 자는 중에 들어도 앉은 몸의 바닥은 같다. 앉은 몸의 바닥은 좌우로 돌린 정도(yaw)와 상관없다(측정).
    private func sittingFloor() -> CGFloat? {
        guard let model = Self.model(Self.baseID(key)) else { return nil }
        let facing = SCNNode(), torso = SCNNode()
        facing.addChildNode(torso)
        facing.eulerAngles = SCNVector3(0.22, turn.eulerAngles.y, 0)
        facing.scale = turn.scale
        return Self.bounds(of: assemble(model, on: torso), relativeTo: nil, excludingTail: true).minY
    }

    // 놓은 몸을 바닥에 맞춘다. 자세 이어 주기를 옮긴 뒤(stepMorph)에 부르고, 높인 만큼을 돌려준다.
    // 몸을 눕히는 동안(들린 모델)은 놓을 때 측정한 앉은 몸의 바닥(sittingFloor)을 쓴다. 바닥에 닿기 전에는 무게 중심이 중력으로 떨어지고,
    // 발이 닿으면 몸의 가장 낮은 곳을 바닥에 붙여 둬 눕히며 뒷발이 올라가는 만큼 몸이 내려온다. 뒷발을 축으로 앞으로 넘어가고, 다 눕히면 앞발이 바닥에 닿는다.
    // 몸통을 축으로 눕히며 높이만 중력으로 떨어뜨리면 처음 0.2초 동안 뒷발이 40px 들리고 몸 가운데가 오히려 올라가 놓은 몸이 잠깐 떠 보였다(EOLLA-303 측정).
    // 앉은 모델로 이은 뒤에는 다 앉았을 때 몸의 가장 낮은 곳이 바닥이다. 아래로 가면 받쳐 올리고, 앉으며 몸이 낮아지면 같이 내려간다.
    // 바닥에 부딪는 빠르기만큼 눌렸다 펴진다(touchdown). 바닥에 얹혀 있는 몸은 매 프레임 부딪는 것으로 세지 않는다.
    private func settleDrop(_ now: CFTimeInterval, dt: CGFloat) -> CGFloat {
        guard var fall = drop else { return 0 }
        let before = raise
        let reach = dropReach()
        // 몸의 가장 낮은 곳이 sway 높이(raise)보다 얼마나 위에 있는지. 눌린 몸은 sway 자리를 기준으로 줄어들어 눌린 만큼 곱한다.
        let low = lift + swapOffset.y + reach.low * CGFloat(sway.scale.y)
        let support: CGFloat
        if fall.turnedOver {
            if !fall.seated {
                // 바닥을 바꾼 첫 프레임은 받쳐 주는 높이의 빠르기를 새로 측정한다.
                fall.seated = true
                fall.support = nil
                // 발을 딛고 넘어가 앞발이 바닥에 닿았으면 눌렸다 펴진다.
                if fall.planted, !fall.landed {
                    fall.landed = true
                    touchdown = (now, 0.1 * min(1, fall.rise))
                }
            }
            support = reach.floor - low
        } else {
            // 바닥을 측정하지 못했으면 놓은 자리의 발 높이를 바닥으로 삼는다.
            let floor = fall.floor ?? raise + low
            // 매달린 발이 앉은 몸의 바닥보다 조금 내려가 있을 때가 있다(웰시코기를 걷다 들면 6px쯤). 그만큼은 눕히는 동안 바닥으로 올린다.
            // 몸을 눕히는 것과 같은 박자(시간의 제곱)로 올려, 몸이 아직 천천히 넘어가는 처음에 몸 가운데가 들리지 않게 한다.
            let sink = fall.sink ?? min(0, raise + low - floor)
            fall.floor = floor
            fall.sink = sink
            let x = min(1, CGFloat(now - fall.at) / fall.turnover)
            support = floor + sink * (1 - x * x) - low
            if !fall.planted {
                // 바닥에 닿기 전에는 무게 중심이 중력으로 떨어지고, 몸은 무게 중심을 축으로 돌아 눕는다.
                let center = lift + swapOffset.y + dropCenter() * CGFloat(sway.scale.y)
                let start = fall.center ?? raise + center
                fall.center = start
                let t = CGFloat(now - fall.at)
                raise = start - Self.gravity * t * t / 2 - center
                fall.velocity = -Self.gravity * t
            }
        }
        // 몸을 눕히는 동안 바닥에 닿은 발은 떼지 않는다. 그 밖에는 바닥이 아래에서 받쳐 주기만 한다.
        let sticky = fall.planted && !fall.turnedOver
        if raise < support + 0.0001 || sticky {
            // 바닥이 받쳐 주는 높이가 바뀌는 빠르기. 앉으며 몸이 낮아지면 바닥이 몸 쪽으로 올라온다.
            let rising = fall.support.map { dt > 0 ? (support - $0) / dt : 0 } ?? 0
            // 이번 프레임에 더한 중력은 빼고 본다.
            let impact = rising - (fall.velocity + Self.gravity * dt)
            if !fall.landed, !sticky, impact > 12 {
                fall.landed = true
                touchdown = (now, min(0.14, impact * 0.003))
            }
            if !fall.turnedOver { fall.planted = true }
            raise = support
            // 내려가는 바닥에 얹힌 몸은 같이 내려간다. 올라오는 바닥이 몸을 위로 튕기지는 않는다.
            fall.velocity = min(0, rising)
        }
        fall.support = support
        drop = fall
        // 앉은 모델로 잇고, 다 앉아 바닥에 얹혀 눌림도 끝나면 마친다. 남은 높이(거의 0)는 평소처럼 0으로 맞춘다.
        let pressed = touchdown.map { now < $0.at + 0.22 } ?? false
        if (landingUpdate == nil && fall.seated && morphTracks.isEmpty && raise <= support + 0.001 && !pressed) || now - fall.at > 2 { drop = nil }
        let shift = raise - before
        if shift != 0 { Self.place(sway, at: SCNVector3(swapOffset.x + walkNudge, raise + lift + swapOffset.y, 0)) }
        return shift
    }

    // 몸(꼬리 제외)의 무게 중심 높이(sway 좌표). 부위 상자의 부피로 무게를 준다.
    private func dropCenter() -> CGFloat {
        var weight: Float = 0, sum: Float = 0
        for (name, node) in parts where !node.isHidden && name != "tail" {
            guard let (low, high) = node.geometry?.boundingBox else { continue }
            let lo = SIMD3<Float>(low), hi = SIMD3<Float>(high)
            let size = simd_max(hi - lo, SIMD3(repeating: 0.01))
            let volume = size.x * size.y * size.z
            weight += volume
            sum += volume * node.simdConvertPosition((lo + hi) * 0.5, to: sway).y
        }
        return weight > 0 ? CGFloat(sum / weight) : 0
    }

    // 쓰다듬는 동안 머리 위에서 하트가 0.5초쯤마다 하나씩 떠오른다. 펫 키에 맞춰 크기를 정한다.
    private func floatHeart(_ now: CFTimeInterval) {
        guard now >= nextHeart else { return }
        nextHeart = now + .random(in: 0.45...0.7)
        let bounds = worldBounds()
        let size = min(1.8, max(1.0, (bounds.maxY - bounds.minY) / 11))
        let x = (bounds.minX + bounds.maxX) / 2 + CGFloat.random(in: -2...2)
        effects.heart(at: SCNVector3(x, bounds.maxY + 0.5, bounds.maxZ + 1), size: size)
    }

    // MARK: 생각 풍선
    // 앉아서 깨어 있을 때만 띄운다. 자거나 걷거나 들리거나 먹거나 쓰다듬는 동안에는 띄우지 않는다.
    private func stepThought(_ now: CFTimeInterval, dt: CGFloat, awake: Bool) {
        let can = awake && !craving.isEmpty && key != "egg" && !livePetting
        if let shown = shownThought {
            if !can || now >= thoughtUntil || !craving.contains(shown) {
                hideThought(animated: true)
                nextThought = now + (briskThoughts ? 0.35 : .random(in: 14...22))
            } else {
                if now >= nextThoughtSpot, let spot = thoughtSpot(size: thoughtSize) {
                    nextThoughtSpot = now + 0.1
                    thoughtTarget = (spot.point.x, spot.mirrored)
                }
                if let target = thoughtTarget {
                    thoughtX += (target.x - thoughtX) * min(1, dt * 10)
                    effects.moveThought(x: thoughtX, mirrored: target.mirrored)
                }
            }
        } else if !can {
            // 깨어나거나 다 먹은 직후에 바로 뜨지 않게 조금 기다린다.
            nextThought = max(nextThought, now + (briskThoughts ? 0.3 : 3))
        } else if now >= nextThought {
            thoughtTurn += 1
            if showThought(craving[thoughtTurn % craving.count], animated: true) { thoughtUntil = now + (briskThoughts ? 2.2 : 5) } else { nextThought = now + (briskThoughts ? 0.5 : 20) }
        }
    }

    // 움직임 줄이기에서는 프레임 구동이 없다. 원하는 동안 풍선을 움직임 없이 그대로 둔다.
    private func stillThought() {
        let can = !craving.isEmpty && mealID == nil && key != "egg" && !keyIsWalk && !keyIsSleep
            && liveMood != .held && liveMood != .asleep && liveMood != .sleepy && !livePetting
        if can, shownThought != craving[0] { showThought(craving[0], animated: false) } else if !can, shownThought != nil { hideThought(animated: false) }
    }

    @discardableResult
    private func showThought(_ id: String, animated: Bool) -> Bool {
        guard let item = thoughtItem(id) else { return false }
        let bounds = worldBounds()
        // 펫 크기 100%에서 폭이 30pt쯤으로, 알의 느낌표 말풍선과 비슷하다. 51pt였을 때는 머리만큼 커서 펫보다 먼저 보였다(EOLLA-391).
        // 아기도 그림을 알아볼 수 있게 0.5보다 작게는 줄이지 않는다.
        thoughtSize = min(0.6, max(0.5, (bounds.maxY - bounds.minY) / 33))
        guard let spot = thoughtSpot(size: thoughtSize) else { return false }
        effects.thought(item, at: spot.point, size: thoughtSize, mirrored: spot.mirrored, animated: animated)
        thoughtX = spot.point.x
        thoughtTarget = (spot.point.x, spot.mirrored)
        nextThoughtSpot = CACurrentMediaTime() + 0.1
        shownThought = id
        return true
    }

    private func hideThought(animated: Bool) {
        effects.stopThought(animated: animated)
        shownThought = nil
    }

    // 풍선 맨 아래 가운데가 놓일 자리. 얼굴을 가리지 않게 꼬리 쪽(비어 있는 쪽) 몸 끝에서 머리 위로 뜬다.
    // 옆 0.5, 아래 4.3은 풍선의 작은 점이 머리 모서리에 닿는 자리다. 풍선 크기를 바꾸면 이 둘도 같이 맞춘다.
    // 화면 밖으로 나가지 않게 안쪽으로 당긴다. 풍선이 몸 왼쪽에 뜨면 mirrored다.
    private func thoughtSpot(size: CGFloat) -> (point: SCNVector3, mirrored: Bool)? {
        guard let lens = camera.camera else { return nil }
        let whole = worldBounds(), bounds = worldBounds(excludingTail: true)
        // 꼬리가 몸 밖으로 더 나온 쪽. 꼬리가 없거나 숨었으면 바라보는 쪽의 반대다.
        let right = whole.maxX - bounds.maxX, left = bounds.minX - whole.minX
        let side: CGFloat = max(right, left) > 0.5 ? (right >= left ? 1 : -1) : -seenSide
        let aspect = view.map { $0.bounds.width / max(1, $0.bounds.height) } ?? 1.2
        let half = lens.orthographicScale * aspect - (PetEffects.thoughtHalf + 0.3) * size
        let x = min(camera.position.x + half, max(camera.position.x - half, (side > 0 ? bounds.maxX : bounds.minX) - side * 0.5 * size))
        let y = min(bounds.maxY - 4.3 * size, camera.position.y + lens.orthographicScale - (PetEffects.thoughtHeight + 0.8) * size)
        return (SCNVector3(x, y, whole.maxZ + 5), side < 0)
    }

    // 풍선에 담을 픽셀 그림. 간식을 원하면 고기, 음료를 원하면 물방울이다.
    private func thoughtItem(_ id: String) -> SCNNode? {
        guard let food = PetFood.find(id) else { return nil }
        return effects.thoughtIcon(food.kind == .drink ? .water : .food)
    }

    // 처진 눈꺼풀은 시무룩할 때 눈을 뜨고 있으면 보인다(감은 눈, 들림, 먹는 중에는 숨김).
    // 프레임 구동이 없는 움직임 줄이기에서도 맞도록 update 끝에서도 부른다.
    private func applyDroop() {
        guard let droop = parts["eyesDroop"] else { return }
        let show = sulky && liveMood != .held && liveMood != .asleep && liveMood != .sleepy && mealID == nil && (parts["eyesClosed"]?.isHidden ?? true)
        if droop.isHidden == show { droop.isHidden = !show }
    }

    // 눈물: 시무룩한 눈을 뜨고 있을 때 가끔 한쪽 눈꼬리에서 작은 물방울 하나가 볼을 따라 똑 떨어진다(사용자 요청, 2026-11-17).
    // 담백하게 두려고 7에서 12초에 한 방울, 두 눈을 번갈아, 걷는 동안에는 흘리지 않는다. 프레임 구동이 있을 때만(움직임 줄이기에서는 없음).
    // 독수리는 눈물을 보이지 않는다. 배고프면 반쯤 감은 눈으로 노려볼 뿐이다.
    private var nextTear: CFTimeInterval = 0
    private var tearSide: CGFloat = 1
    private static let tearMaterial: SCNMaterial = {
        let material = SCNMaterial()
        material.diffuse.contents = NSColor(red: 0.62, green: 0.84, blue: 0.98, alpha: 1)
        material.emission.contents = NSColor(red: 0.18, green: 0.30, blue: 0.40, alpha: 1)
        material.lightingModel = .lambert
        return material
    }()
    private func stepTears(_ now: CFTimeInterval, walking: Bool) {
        guard !keyStruts, let droop = parts["eyesDroop"], !droop.isHidden, !walking, let head = parts["head"] else {
            nextTear = max(nextTear, now + 3)
            return
        }
        if nextTear == 0 { nextTear = now + .random(in: 2...4) }
        guard now >= nextTear else { return }
        nextTear = now + .random(in: 7...12)
        tearSide = -tearSide
        let (low, high) = droop.boundingBox
        let x = tearSide > 0 ? high.x - 0.45 : low.x + 0.45
        let start = head.convertPosition(SCNVector3(x, low.y - 0.1, high.z + 0.08), from: droop)
        let tear = SCNNode(geometry: SCNBox(width: 0.5, height: 0.62, length: 0.24, chamferRadius: 0))
        tear.geometry?.firstMaterial = Self.tearMaterial
        tear.name = "tear"
        tear.position = start
        tear.scale = SCNVector3(0.2, 0.2, 0.2)
        head.addChildNode(tear)
        let grow = SCNAction.scale(to: 1, duration: 0.25)
        grow.timingMode = .easeOut
        let fall = SCNAction.moveBy(x: 0, y: -2.1, z: 0.05, duration: 1.2)
        fall.timingMode = .easeIn
        let fade = SCNAction.sequence([.wait(duration: 0.65), .fadeOut(duration: 0.45)])
        tear.runThenRemove(.sequence([grow, .group([fall, fade])]))
    }

    // MARK: 스스로 하는 시선
    // 커서를 따라가지 않고 펫이 스스로 볼 곳을 고른다. 4에서 9초마다 다음 볼 곳을 정하고, 시선을 옮길 때 눈을 한 번 깜빡인다.
    // 1. 보던 쪽(바라보는 쪽 각도의 75%) 40%
    // 2. 정면(사용자 쪽), 고개를 살짝 든다 25%
    // 3. 반대쪽 15%
    // 4. 위(고개를 든다) 10%
    // 5. 아래(바닥을 킁킁, 고개를 숙인다) 10%
    private enum Look { case rest, front, other, up, down }
    private var look = Look.rest
    private var lookUntil: CFTimeInterval = CACurrentMediaTime() + .random(in: 4...9)
    private func attention(_ now: CFTimeInterval, rest: CGFloat) -> (yaw: CGFloat, pitch: CGFloat) {
        func aim(_ look: Look) -> (yaw: CGFloat, pitch: CGFloat) {
            switch look {
            case .rest: return (rest * 0.75, 0)
            case .front: return (0, -0.05)
            case .other: return (-rest * 0.6, 0)
            case .up: return (rest * 0.5, -0.16)
            case .down: return (rest * 0.6, 0.14)
            }
        }
        // 새가 버릇과 기지개를 하는 동안은 돌아앉지 않는다. 거울상이 바뀌면 고르던 날개가 반대쪽으로 넘어간다.
        if now >= lookUntil, !keyFlies || quirk == nil && stretchAt == nil && nextAct == nil {
            let before = aim(look)
            // 독수리는 바닥을 킁킁대지 않는다. 턱을 들고 먼 곳을 보거나 돌아앉고, 가끔(20%) 보는 사람을 정면으로 노려본다.
            let roll = keyStruts ? [0.2, 0.2, 0.2, 0.5, 0.5, 0.7, 0.7, 0.85, 0.85, 0.85].randomElement() ?? 0.2 : Double.random(in: 0..<1)
            // 관리 화면과 도감에서는 반대쪽으로 돌아서지 않는다. 크게 보이는 무대에서 몸을 통째로 뒤집으면 어색하다. 그만큼 정면을 더 본다.
            let next: Look = roll < 0.4 ? .rest : roll < 0.65 ? .front : roll < 0.8 ? (displayOnly ? .front : .other) : roll < 0.9 ? .up : .down
            setLook(next, until: now + (next == .rest ? .random(in: 4...9) : keyStruts ? .random(in: 3...6) : .random(in: 1.5...4)))
            // 몸이 크게 돌아가는 시선(정면, 반대쪽)은 0.5초쯤에 걸쳐 돈다. 쉬는 박자(초당 30장)면 끊겨 보여 도는 동안 boost로 올린다(EOLLA-207).
            // 고개만 살짝 드는 정도는 그대로 둔다. 몇 초마다 바뀌므로 모두 올리면 쉬는 동안 그리는 양이 크게 는다.
            if abs(aim(look).yaw - before.yaw) > 0.2 { boost(0.8) }
            // 참새는 미끄러지듯 돌지 않고 제자리에서 콩 뛰어 돌아앉는다. 몸은 뜬 동안 거의 다 돌아간다(tick의 yaw).
            // 독수리는 두 발을 번갈아 떼며 천천히 돌아서고(waddle), 갈매기는 발을 동동 구르며 돌아선다(PetGull). 올빼미는 고개부터 돌린 뒤 두 발을 한 번씩 옮겨 디딘다(stepTurn).
            if plop == nil, morphTracks.isEmpty, abs(aim(look).yaw - before.yaw) > 0.25 {
                if keyHops, !sulky {
                    hopAt = now
                    hopBig = false
                } else if keyToddles {
                    shuffleAt = now
                }
            }
        }
        return aim(look)
    }

    // 참새는 앉아서도 잠시도 가만있지 않는다. 0.5에서 1.6초마다 고개를 홱 돌려 갸웃하고 멈추며, 다섯 번에 한 번은 한참 바라본다. 세 번에 한 번은 앞으로 돌아온다.
    // 버릇과 기지개는 고개를 앞에서부터 움직이므로 그동안은 앞을 본다.
    private func glanceAround(_ now: CFTimeInterval) {
        if quirk != nil || stretchAt != nil || nextAct != nil {
            glance = SCNVector3Zero
            nextGlance = now + (keyToddles ? .random(in: 0.8...2) : .random(in: 0.3...0.8))
        } else if now >= nextGlance, keyToddles {
            // 올빼미는 몸을 가만히 두고, 2.5에서 6초마다 고개만 스윽 돌려 한 곳을 지그시 바라본다. 절반 가까이는 앞으로 돌아온다.
            // 고개의 y는 모델 기준이라 늘 음수가 보는 사람 쪽이다. 그쪽으로는 어깨 너머까지, 반대쪽으로는 얼굴이 숨지 않을 만큼만 돌린다.
            let roll = Double.random(in: 0..<1), from = glance.y
            glance = roll < 0.45 ? SCNVector3Zero : SCNVector3(.random(in: -0.12...0.1), roll < 0.8 ? -.random(in: 0.45...1.15) : .random(in: 0.25...0.5), 0)
            // 돌린 쪽으로만 눕힌다(gaze).
            headTilt = Bool.random() ? 0 : (glance.y == 0 ? Bool.random() : glance.y > 0) ? .random(in: 0.12...0.36) : -.random(in: 0.12...0.36)
            nextGlance = now + .random(in: 2.5...6)
            if abs(glance.y - from) > 0.3 { boost(0.9) }
        } else if now >= nextGlance, keySwaggers {
            // 갈매기는 참새처럼 잠시도 쉬지 않고 두리번거리지는 않지만, 먹을 것이 있나 자주 고개를 돌려 갸웃한다.
            glance = Int.random(in: 0..<3) == 0 ? SCNVector3Zero : SCNVector3(.random(in: -0.14...0.1), (Bool.random() ? 1 : -1) * .random(in: 0.25...0.7), 0)
            headTilt = (Bool.random() ? 1 : -1) * .random(in: 0.06...0.22)
            nextGlance = now + .random(in: 1...3.4)
        } else if now >= nextGlance {
            glance = Int.random(in: 0..<3) == 0 ? SCNVector3Zero : SCNVector3(.random(in: -0.1...0.06), (Bool.random() ? 1 : -1) * .random(in: 0.25...0.55), 0)
            headTilt = (Bool.random() ? 1 : -1) * .random(in: 0.06...0.24)
            nextGlance = now + (Int.random(in: 0..<5) == 0 ? .random(in: 2.5...4.5) : .random(in: 0.5...1.6))
        }
    }

    // 독수리의 고개. 턱을 조금 든 채 3에서 7초마다 천천히 돌려 한참 바라본다. 절반은 보는 사람을 외면하고, 다섯 번에 한 번쯤 몸은 그대로 둔 채 눈길만 슬쩍 준다(곁눈질).
    // 고개 각도(y)는 양수가 외면, 음수가 보는 사람 쪽이다. 왼쪽을 보고 앉아도 거울상이라 같다.
    private func stareAround(_ now: CFTimeInterval) {
        if quirk != nil || stretchAt != nil {
            glance = SCNVector3(-0.05, 0, 0)
            nextGlance = now + .random(in: 0.8...2)
        } else if now >= nextGlance {
            let roll = Int.random(in: 0..<10)
            let next = switch roll {
            case ..<5: SCNVector3(.random(in: -0.12 ... -0.04), .random(in: 0.3...0.6), 0)
            case ..<7: SCNVector3(.random(in: -0.02...0.04), -.random(in: 0.3...0.5), 0)
            default: SCNVector3(.random(in: -0.16 ... -0.06), .random(in: -0.1...0.15), 0)
            }
            // 크게 돌릴 때 눈을 한 번 깜빡이고, 도는 동안은 끊겨 보이지 않게 더 자주 그린다.
            if abs(next.y - glance.y) > 0.3 {
                shutUntil = max(shutUntil, now + 0.14)
                boost(0.9)
            }
            glance = next
            nextGlance = now + (5..<7 ~= roll ? .random(in: 1.4...2.6) : .random(in: 3...7))
        }
    }

    // 올빼미의 고개를 목표로 옮긴다. 두 번 걸러 천천히 움직이기 시작해 천천히 멈춘다. 한 번만 거르면 첫 프레임부터 빨라 참새처럼 홱 돌아갔다.
    // 돌린 쪽과 반대로 눕히면 턱이 가슴에 파묻혀 앞가슴 깃이 얼굴판을 뚫고 나온다. 많이 돌렸을수록 덜 눕힌다.
    private func gaze(_ goal: SCNVector3, dt: CGFloat) {
        let across = goal.y * goal.z < 0 ? max(0, 1 - abs(goal.y) / 0.4) : 1
        gazeLead = Self.approach(gazeLead, SCNVector3(goal.x, goal.y, goal.z * across), rate: (7, 7, 7), dt: dt)
        headRest = Self.approach(headRest, gazeLead, rate: (9, 9, 9), dt: dt)
    }

    private func setLook(_ next: Look, until: CFTimeInterval) {
        lookUntil = until
        // 참새와 갈매기는 고개를 크게 갸웃한다. 조금씩만 기울이면 가만히 있는 것과 구별되지 않아, 갸웃할 때는 늘 0.12라디안을 넘긴다. 독수리는 갸웃하지 않는다. 올빼미는 고개를 따로 돌린다(glanceAround).
        if !keyToddles { headTilt = keyHops || keySwaggers ? (Bool.random() ? 1 : -1) * .random(in: 0.12...0.24) * (next == .front ? 0.5 : 1) : keyStruts ? .random(in: -0.03...0.03) : .random(in: -0.07...0.07) }
        guard next != look else { return }
        look = next
        // 올빼미는 눈을 천천히 깜빡인다.
        shutUntil = max(shutUntil, CACurrentMediaTime() + (keyToddles ? 0.2 : 0.1))
    }

    // 화면에 담는 범위. 알에서 아기로 바뀔 때는 갑자기 바뀌지 않고 천천히 물러난다.
    // height를 주지 않으면 지금 높이를 그대로 둔다.
    func frame(scale: CGFloat, height: CGFloat? = nil, animated: Bool = false) {
        let height = height ?? camera.position.y
        guard let lens = camera.camera, lens.orthographicScale != scale || camera.position.y != height else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.45 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        lens.orthographicScale = scale
        camera.position.y = height
        SCNTransaction.commit()
    }

    // 펫이 화면 높이의 fill만큼 차지하도록 카메라를 맞춘다. 단계마다 fill을 키워 숫자 없이 크기만으로 자란 게 보이게 한다.
    // aspect는 화면의 가로 대 세로 비율이다. 넓은 자세(걷기, 잠)도 가로 85% 안에 들어온다.
    // MARK: 끌어서 돌려 보기 (관리 창 무대, PetSCNView가 부른다)

    func beginSpin() -> Bool {
        guard mealID == nil, !key.isEmpty else { return false }
        // 위아래로 돌리기 전 제자리에서 몸 가운데를 잰다. 이미 기울어 있으면 처음 잰 축을 그대로 쓴다.
        if !spinActive {
            let bounds = worldBounds(settled: true)
            let center = SCNVector3(0, (bounds.minY + bounds.maxY) / 2, bounds.floor.z)
            tumble.position = center
            tumble.pivot = SCNMatrix4MakeTranslation(center.x, center.y, center.z)
        }
        spinning = true
        spinReturning = false
        // 관성으로 도는 중에 다시 잡으면 그 자리에서 손에 붙는다. 보이는 각도에서 다시 시작해 튀지 않는다.
        spinGoal = spin
        tiltGoal = tilt
        spinSpeed = 0
        tiltSpeed = 0
        spinTouchedAt = CACurrentMediaTime()
        spinLively = true
        spinFast = true
        reportRotation()
        return true
    }

    // 돌려 본 각도를 원래 방향으로 되돌린다(아이템 화면의 되돌리기 버튼). 끄는 중에는 받지 않는다.
    func resetSpin() {
        guard spinActive, !spinning else { return }
        spinSpeed = 0
        tiltSpeed = 0
        if driving, !scene.isPaused {
            beginReturn()
            spinLively = true
            reportRotation()
        } else {
            snapBack()
        }
    }

    // 가까운 쪽으로 돌아오도록 보이는 각도와 목표를 같은 바퀴 수만큼 함께 옮긴 뒤 목표를 0에 둔다.
    private func beginReturn() {
        let turns = spin - spin.remainder(dividingBy: 2 * .pi)
        spin -= turns
        let tumbles = tilt - tilt.remainder(dividingBy: 2 * .pi)
        tilt -= tumbles
        spinGoal = 0
        tiltGoal = 0
        spinReturning = true
    }

    // 프레임 구동이 없을 때(움직임 줄이기, 멈춘 장면): 관성 없이 0.45초에 걸쳐 원래 방향으로 돌아온다.
    private func snapBack() {
        spin = spinGoal.remainder(dividingBy: 2 * .pi)
        tilt = tiltGoal.remainder(dividingBy: 2 * .pi)
        turn.eulerAngles.y = yaw + spin
        applyTilt()
        resetSpinState()
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.45
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        turn.eulerAngles.y = yaw
        applyTilt()
        SCNTransaction.commit()
    }

    // 돌려 본 각도가 남았는지 부르는 쪽(onRotated)에 알린다. 바뀔 때만, 화면을 그리는 도중이 아니게 다음 차례에 알린다.
    var onRotated: ((Bool) -> Void)?
    private var reportedRotation = false
    private func reportRotation() {
        let rotated = spinActive && !spinReturning
        guard rotated != reportedRotation else { return }
        reportedRotation = rotated
        let report = onRotated
        DispatchQueue.main.async { report?(rotated) }
    }

    // 돌려 본 각도가 남았거나 도는 중이다. 이 동안은 거울상과 스스로 몸 돌리기를 쉰다.
    private var spinActive: Bool {
        spinning || spin != 0 || tilt != 0 || spinGoal != 0 || tiltGoal != 0 || spinSpeed != 0 || tiltSpeed != 0
    }

    // yaw는 좌우로 끈 각도, pitch는 위아래로 끈 각도다(아래로 끌면 양수).
    func spin(by yaw: CGFloat, pitch: CGFloat = 0) {
        guard spinning else { return }
        spinGoal += yaw
        tiltGoal += pitch
        spinTouchedAt = CACurrentMediaTime()
        // 움직임 줄이기와 멈춘 장면은 프레임 구동이 없으므로 여기서 바로 돌린다.
        if !driving || scene.isPaused {
            spin = spinGoal
            tilt = tiltGoal
            turn.eulerAngles.y = self.yaw + spin
            applyTilt()
        }
    }

    // speed는 놓기 직전 끈 속도(초당 라디안)다. x는 좌우, y는 위아래.
    func endSpin(speed: CGPoint) {
        guard spinning else { return }
        spinning = false
        spinTouchedAt = CACurrentMediaTime()
        if driving, !scene.isPaused {
            spinSpeed = max(-14, min(14, speed.x))
            tiltSpeed = max(-14, min(14, speed.y))
            if spinSpeed == 0, tiltSpeed == 0 { spinFast = false }
            return
        }
        // 움직임 줄이기: 관성 없이 가까운 쪽으로 원래 방향에 돌아온다. 가만히 둔 펫(still)은 돌린 각도에 그대로 둔다.
        if still {
            spinLively = false
            spinFast = false
            return
        }
        snapBack()
    }

    private func resetSpinState() {
        spin = 0
        spinGoal = 0
        spinVelocity = 0
        spinSpeed = 0
        tilt = 0
        tiltGoal = 0
        tiltVelocity = 0
        tiltSpeed = 0
        spinning = false
        spinReturning = false
        spinLively = false
        spinFast = false
        reportRotation()
    }

    // 오일러 각을 통째로 넣는다. 한 성분만 바꾸면 SceneKit이 90도를 넘은 회전을 다른 각으로 풀어 되돌릴 수 있다.
    private func applyTilt() {
        tumble.eulerAngles = SCNVector3(tilt, 0, 0)
    }

    // 모델이 바뀌거나 먹기 시작할 때 돌려 본 각도를 버린다.
    private func dropSpin() {
        if spin != 0 { turn.eulerAngles.y -= spin }
        resetSpinState()
        applyTilt()
    }

    // 임계 감쇠 스프링으로 목표를 따라간다(Game Programming Gems 4의 SmoothDamp). 프레임 간격이 커져도 넘치거나 흔들리지 않는다.
    private static func follow(_ value: inout CGFloat, to goal: CGFloat, velocity: inout CGFloat, time: CGFloat, dt: CGFloat) {
        let omega = 2 / time
        let x = omega * dt
        let decay = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
        let change = value - goal
        let push = (velocity + omega * change) * dt
        velocity = (velocity - omega * push) * decay
        value = goal + (change + push) * decay
    }

    private func stepSpin(_ now: CFTimeInterval, dt: CGFloat) {
        guard spinActive else {
            if spinLively { spinLively = false }
            if spinFast { spinFast = false }
            return
        }
        if !spinning {
            if spinSpeed != 0 || tiltSpeed != 0 {
                // 관성: 목표가 놓은 속도로 계속 가다가 서서히 멈춘다.
                spinGoal += spinSpeed * dt
                tiltGoal += tiltSpeed * dt
                let decay = exp(-dt * 3.5)
                spinSpeed *= decay
                tiltSpeed *= decay
                if abs(spinSpeed) < 0.05 { spinSpeed = 0 }
                if abs(tiltSpeed) < 0.05 { tiltSpeed = 0 }
                if spinSpeed == 0, tiltSpeed == 0 { spinTouchedAt = now; spinFast = false }
            } else if !spinReturning, !still, now - spinTouchedAt > Self.spinReturnDelay {
                beginReturn()
            }
        }
        let time = spinReturning ? Self.spinReturn : Self.spinFollow
        Self.follow(&spin, to: spinGoal, velocity: &spinVelocity, time: time, dt: dt)
        Self.follow(&tilt, to: tiltGoal, velocity: &tiltVelocity, time: time, dt: dt)
        let settled = abs(spin - spinGoal) < 0.002 && abs(tilt - tiltGoal) < 0.002 && abs(spinVelocity) < 0.01 && abs(tiltVelocity) < 0.01
        if spinReturning, settled {
            resetSpinState()
        } else if still, settled, !spinning, !spinReturning, spinSpeed == 0, tiltSpeed == 0, spinLively {
            // 가만히 둔 펫은 돌린 각도에 멈춘 뒤 쉬는 박자로 낮춘다. 각도는 그대로 둔다.
            spinLively = false
            spinFast = false
        }
        applyTilt()
    }

    // 마지막으로 맞춘 무대. 옷은 구름 속에서 조금 늦게 갈아입으므로(change) 입은 뒤에 이 값으로 다시 맞춘다.
    private var stage: (aspect: CGFloat, fill: CGFloat)?
    func fit(aspect: CGFloat, fill: CGFloat) {
        stage = (aspect, fill)
        if displayOnly, let fitted, fitted.model == key, fitted.aspect == aspect, fitted.fill == fill { return }
        // 몸에 걸린 연출(부화 뒤 0.6배에서 커지기, 펫 바꾸기의 0.01배, 졸 때 낮아지기, 기울기)은 빼고 제 크기로 잰다.
        // 연출 도중에 재면 작아진 몸에 맞춰 카메라가 다가간 채 그 값을 기억해, 연출이 끝난 뒤 아기와 새 알이 크게 남았다(2026-11-24).
        // 숨쉬기, 웅크림, 폴짝을 주는 노드(bounce)도 같이 뺀다. 졸며 웅크린 몸에 맞추면 깬 뒤 펫이 커 보였다(EOLLA-304).
        let (scale, angles, offset) = (body.scale, body.eulerAngles, body.position)
        let (rest, restHeight, whirled) = (bounce.scale, bounce.position, whirl.simdOrientation)
        whirl.simdOrientation = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
        body.scale = SCNVector3(1, 1, 1)
        body.eulerAngles = SCNVector3Zero
        // 퍼덕이거나 쪼느라 몸을 옮긴 새도 제자리에서 잰다.
        if keyFlies { body.position = SCNVector3Zero }
        bounce.scale = SCNVector3(1, 1, 1)
        bounce.position = SCNVector3Zero
        // 입은 아이템(모자 등)도 넣어 잰다. 빼면 큰 무대에서 모자 끝이 잘렸다(EOLLA-292).
        // outfitRoom이 있으면(아이템 화면) 입었든 안 입었든 머리 위에 펫 키의 그만큼을 늘 비워 둔다. 아이템에 포인터를 올려 입어 볼 때마다 펫 크기가 바뀌지 않는다.
        // 자세를 잇는 중이면 이어 주기가 끝난 자리로 측정한다. 도중의 자리로 맞추면 카메라가 따라 움직였다.
        var bounds = worldBounds(includingOutfit: true, settled: true)
        if let outfitRoom {
            let pet = worldBounds(settled: true)
            bounds.maxY = max(bounds.maxY, pet.maxY + (pet.maxY - pet.minY) * outfitRoom)
        }
        body.scale = scale
        body.eulerAngles = angles
        body.position = offset
        bounce.scale = rest
        bounce.position = restHeight
        whirl.simdOrientation = whirled
        let height = bounds.maxY - bounds.minY, width = bounds.maxX - bounds.minX
        guard height > 0 else { return }
        let lens = max(height / 2 / fill, width / 2 / 0.85 / aspect, 6)
        frame(scale: lens, height: (bounds.minY + bounds.maxY) / 2 + lens * 0.06)
        camera.position.x = (bounds.minX + bounds.maxX) / 2
        fitted = (key, aspect, fill)
    }

    // 지금 모델의 가로 가운데, 아래에서 위로 fraction만큼 올라간 곳의 장면 좌표. 효과를 띄울 자리를 잡는다.
    private func anchor(_ fraction: CGFloat) -> SCNVector3 {
        let bounds = worldBounds()
        return SCNVector3((bounds.minX + bounds.maxX) / 2, bounds.minY + (bounds.maxY - bounds.minY) * fraction, bounds.maxZ)
    }

    // 값이 바뀌면 둘레로 반짝임이 퍼진다. 처음 값은 기준으로만 기억한다(화면을 열자마자 터지지 않게).
    private var celebrated: Int?
    func celebrate(_ count: Int, reduced: Bool) {
        defer { celebrated = count }
        guard let celebrated, celebrated != count, !reduced else { return }
        boost(1.5)
        burstAround()
    }

    // 몸 둘레에서 바깥으로 퍼지는 반짝임. 얼굴을 가리지 않는다. 축하와 아기 등장에 같이 쓴다.
    private func burstAround() {
        effects.burst(at: anchor(0.5), count: 14, distance: 4...8, size: 1.1, inset: halfWidth + 1)
    }

    private var halfWidth: Float {
        let bounds = worldBounds()
        return Float(bounds.maxX - bounds.minX) / 2
    }

    func update(modelID: String, color: String, mood: PetMood, reduced: Bool, rare: Bool = false, egg: EggPhase? = nil, walking: Int = 0, meal: PetMeal? = nil, work: PetWork? = nil, petting: Bool = false, craving: [String] = []) {
        // 가만히 둔 펫(still)은 움직임 줄이기처럼 숨쉬기, 깜빡임, 하품 같은 스스로 하는 동작을 하지 않는다. 끌어 돌리기는 그대로 된다.
        let reduced = reduced || still
        paint = (color, rare)
        if self.craving.isEmpty, !craving.isEmpty { nextThought = CACurrentMediaTime() + (briskThoughts ? 0.3 : 2) }
        self.craving = craving
        defer { if !driving { stillGull(); stillThought() } }
        noteHead()
        if petting != livePetting {
            livePetting = petting
            // 앉은 몸은 쓰다듬는 자세를 sitPose가 세기로 옮기므로 하던 버릇만 거둔다. 알, 먹이 연출, 움직임 줄이기에서는 전처럼 기분 동작을 다시 건다.
            // 전에는 늘 기분 동작을 다시 걸어 숨쉬기가 처음부터 다시 시작하고 하던 버릇과 하품이 한 프레임에 끊겼다(EOLLA-304).
            if driving, key != "egg", mealID == nil { pettingChanged(petting) } else { previousMood = nil }
        }
        // 새 갱신이 오면 떨어지는 동안 미뤄 둔 갱신은 버린다. 아직 떨어지는 중이면 아래에서 새 값으로 다시 미룬다.
        landingUpdate = nil
        if (liveMood == .held && mood != .held) || (keyIsWalk && walking == 0 && mood != .held) {
            setLook(.rest, until: CACurrentMediaTime() + .random(in: 4...9))
        }
        // 놓는 순간: 세워 들어 올렸던 몸은 들린 모델 그대로 둔다. 바닥에 닿은 뒷발을 축으로 몸을 앞으로 눕히고(tick, settleDrop),
        // 다 눕혀 앞발이 닿으면 눌렸다 펴지며 앉은 모델로 잇는다. 전에는 높이를 2.5칸으로 바로 낮추고 세운 몸을 바로 눕혀
        // 놓는 프레임에 몸 전체가 20에서 50px 내려앉았다(EOLLA-303).
        if liveMood == .held, mood != .held, driving {
            releasedAt = CACurrentMediaTime()
            if keyIsWalk, !keySwims, !keyFlies {
                // 몸을 다 눕히는 시간은 들어 올린 높이에서 중력으로 떨어지는 시간의 85%다. 큰 몸일수록 천천히 넘어간다.
                let fall = sqrt(2 * max(0, raise) / Self.gravity)
                drop = Drop(at: releasedAt, rise: rise, turnover: max(0.1, fall * 0.85), tilt: turn.eulerAngles.x, floor: sittingFloor())
                touchdown = nil
            } else if !keyFlies {
                // 세우지 않은 몸(바다거북, 알, 네 발 모델이 없는 모습)은 전처럼 놓고 조금 뒤에 눌렸다 펴진다. 새는 날갯짓하며 스스로 내려앉는다(stepAir).
                raise = min(raise, 2.5)
                rise = 0
                sway.position.y = raise + lift + swapOffset.y
                touchdown = (releasedAt + 0.12, 0.14)
            }
            boost(0.8)
            wasHeld = false
        }
        // 자세를 바꾸기 전에 맥북을 분리해 들린 몸을 따라 올라오지 않게 한다.
        if mood == .held, liveMood != .held { dropLaptop(animated: !reduced) }
        // 푹 자다 깨면 기지개를 한 번 켠다. 잠 모델에서 앉은 모델로 바로 바뀌어 깨는 순간이 없었다.
        if liveMood == .asleep, mood != .asleep, mood != .held, mood.roams { wokeAt = CACurrentMediaTime() }
        mealWake = liveMood == .asleep || liveMood == .sleepy ? liveMood : nil
        liveMood = mood
        if walking != 0 {
            walkSide = walking < 0 ? -1 : 1
        }
        // walking이 2나 -2면 달린다.
        running = abs(walking) > 1
        drive(!reduced)
        liveWalking = walking
        // 푹 잘 때는 잠 자세, 걷는 동안은 걷기 자세 모델로 바꾼다. 그 자세가 없는 모델(알)은 그대로 둔다.
        let shown = mood == .asleep && Self.hasModel(modelID + "-sleep") ? modelID + "-sleep"
            : walking != 0 && mood.roams && Self.hasModel(modelID + "-walk") ? modelID + "-walk"
            // 들렸을 때는 네 발 모델을 세워서 쓴다(프레임 구동). 움직임 줄이기에서는 앉은 모습 그대로다.
            // 고양이와 강아지는 몸통이 짧은 들림 전용 자세(-hold)를 쓴다. 걷기 몸을 세우면 상자처럼 길게 늘어났다(2026-11-22).
            : !reduced && mood == .held && Self.hasModel(modelID + "-hold") ? modelID + "-hold"
            : !reduced && mood == .held && Self.hasModel(modelID + "-walk") ? modelID + "-walk" : modelID
        // 날던 새에게 다른 일(인사, 앉기, 잠, 먹이)이 생기면 먼저 내려앉는다. 발이 닿고 날개를 접으면 tick이 이 갱신을 다시 부른다.
        // 떠 있는 채로 모델을 바꾸면 편 날개가 한 프레임에 접히고 몸이 바닥으로 툭 떨어졌다. 기분이 먼저 바뀌고 걸음(walking)은 다음 프레임에 멈추므로 걸음이 아니라 보일 모델로 가린다.
        // 날아오르려고 걷기 모델로 바꾸는 일은 미루지 않는다.
        if aloft, mood != .held, Self.baseID(key) == Self.baseID(modelID),
           meal?.id != mealID || mealID == nil && shown != key && !shown.hasSuffix("-walk") {
            landingUpdate = { [weak self] in
                self?.update(modelID: modelID, color: color, mood: mood, reduced: reduced, rare: rare, egg: egg, walking: walking,
                             meal: meal, work: work, petting: petting, craving: craving)
            }
            refreshFrameRate()
            applyPaint()
            return
        }
        // 콩 뛰던 새가 할 일을 마치고 앉을 때는 하던 뜀을 마저 뛰고 내려앉은 뒤에 앉는다. 바로 앉히면 뜬 몸이 툭 떨어졌다.
        // 누르기, 쓰다듬기, 맥북, 먹이, 잠은 기다리지 않는다. 뜬 높이는 carryPose가 이어 준다.
        // 기지개를 켜거나 목욕하다 잠들 때도 날개를 접은 뒤에 잠든다. 잠든 몸에는 편 날개가 없어 한 프레임에 사라졌다.
        if driving, Self.baseID(key) == modelID, meal?.id == mealID, mealID == nil,
           midHop && shown == modelID && mood.roams && !petting && work == nil || wingsOut && shown.hasSuffix("-sleep") {
            landingUpdate = { [weak self] in
                self?.update(modelID: modelID, color: color, mood: mood, reduced: reduced, rare: rare, egg: egg, walking: walking,
                             meal: meal, work: work, petting: petting, craving: craving)
            }
            boost(0.5)
            applyPaint()
            return
        }
        if meal?.id != mealID {
            if let meal { startMeal(meal, modelID: modelID, reduced: reduced) } else { endMeal() }
        }
        refreshFrameRate()
        // 먹는 동안은 먹이 연출이 모델과 동작을 정한다.
        guard mealID == nil else { putAwayLaptop(animated: false); applyPaint(); return }
        // 놓아 떨어지는 동안은 들린 모델을 그대로 두고 앉은 모델로 바꾸는 일을 미룬다. 몸을 다 눕히면 tick이 이 갱신을 다시 부른다.
        // 기분 동작(animate)도 그때 건다. 지금 걸면 자세를 되돌려(resetPose) 세운 몸이 한 프레임 누울 수 있다.
        if let fall = drop, !fall.turnedOver, keyIsWalk, shown == Self.baseID(key) {
            landingUpdate = { [weak self] in
                self?.update(modelID: modelID, color: color, mood: mood, reduced: reduced, rare: rare, egg: egg, walking: walking,
                             meal: meal, work: work, petting: petting, craving: craving)
            }
            applyPaint()
            return
        }
        let swapped = key != shown
        if swapped {
            arriving = key == "egg" && previousEgg == .hatching
            // 단계가 올라 모델이 바뀔 때는 카메라 크기도 천천히 옮긴다(아기와 꼬마 18, 어른 19.5). 한 프레임에 바뀌면 펫이 툭 작아졌다.
            let base = Self.baseID
            growing = !reduced && !switching && !key.isEmpty && key != "egg" && base(key) != base(shown)
            rebuild(shown, sitting: true)
            growing = false
            key = shown
            previousMood = nil
            palette = ""
            // 걷다가 앉아 돌아서는 0.5초가 30장으로 떨어져 뚝뚝 끊겼다. 자세가 바뀔 때도 잠깐 부드럽게 그린다.
            if !reduced { boost(0.7) }
        }
        applyPaint()
        applyDroop()
        // 움직임 줄이기에서는 프레임 구동이 없으므로 꼬리와 그림자를 여기서 맞춘다.
        if !driving {
            applyTail(CACurrentMediaTime())
            placeShadow(height: 0, hidden: false, faint: false)
        }
        // 걷기 모델은 오른쪽을 보고 만들어져 있다. 왼쪽으로 걸을 때는 반대로 돌린다.
        if shown.hasSuffix("-walk") || shown.hasSuffix("-hold"), let model = Self.model(shown) {
            if !driving { turn.eulerAngles.y = CGFloat(walking < 0 ? -model.yaw : model.yaw); mirrorForYaw() }
        } else if !driving {
            // 움직임 줄이기: 프레임 구동이 없으므로 바라보는 쪽을 여기서 바로 맞춘다.
            updateFacing()
            yaw = restYaw(shown)
            turn.eulerAngles.y = yaw
            mirrorForYaw()
        }
        // 맥북은 앉은 모습에서만 꺼낸다(걷기, 잠, 들림, 알에서는 넣는다).
        let working = work != nil && modelID != "egg" && shown == modelID && mood != .held && mood != .asleep && mood != .sleepy
        liveWork = working ? work : nil
        // 맥북은 꺼낸 몸에 맞춰 놓는다. 치는 도중에 자라거나 다른 펫으로 바뀌면 새 몸에 맞춰 다시 꺼낸다. 독수리가 밟고 섰던 맥북을 그대로 두면 다음 펫의 몸에 박힌다.
        if working, laptop != nil, laptopBody != modelID { replaceLaptop() }
        if working, laptop == nil { takeOutLaptop(reduced: reduced) } else if !working, laptop != nil { putAwayLaptop(animated: !reduced) }
        // 독수리는 옆으로 서서 자판을 밟는다. 움직임 줄이기에서는 여기서 바로 돌려세운다.
        if working, !driving, keyStruts {
            yaw = workSide * Self.treadTurn
            turn.eulerAngles.y = yaw
            mirrorForYaw()
        }
        let eggPhase = modelID == "egg" ? (egg ?? .calm) : nil
        guard previousMood != mood || previousReduced != reduced || previousEgg != eggPhase || previousWork != liveWork || arriving || switching else { return }
        // 맥북 일만 바뀌면(치기, 생각, 기지개) workPose가 자세를 이어서 옮긴다. animate로 자세를 지우면 팔이 0으로 갔다가 툭 돌아왔다.
        if previousMood == mood, previousReduced == reduced, previousEgg == eggPhase, previousWork != nil, liveWork != nil, !arriving, !switching, !reduced {
            previousWork = liveWork
            return
        }
        previousWork = liveWork
        previousMood = mood
        previousReduced = reduced
        previousEgg = eggPhase
        animate(mood, reduced: reduced)
        // 들림 자세(-hold)가 없는 거북과 물범은 걷던 모델 그대로 들리므로 여기서 머리를 맞춘다. 전에는 자세만 한 프레임에 되돌려,
        // 떠서 헤엄치던 바다거북이 들리는 순간 바닥 높이로 3칸 툭 떨어졌다(EOLLA-392).
        if mood == .held, !swapped, driving, !scene.isPaused, let before = headTarget() { keepHead(at: before) }
        if let eggPhase { animateEgg(eggPhase, mood: mood, reduced: reduced) }
        // 장면이 멈춰 있으면 나오기 연출을 걸지 않는다. 멈춘 채 0.6배나 0.01배로 줄여 두면 그 모습이 그대로 화면에 남는다(EOLLA-30).
        if arriving { if !scene.isPaused { arrive(reduced: reduced) }; arriving = false }
        if !reduced, CACurrentMediaTime() - wokeAt < 1, key == modelID, liveWork == nil { wokeAt = -10; playStretch() }
        // 기분 동작(animate)이 몸 크기를 되돌리므로 그 뒤에 튀어나오기를 건다.
        if switching { switching = false; if !scene.isPaused { popIn() } }
    }

    // 입은 치장 아이템들(EOLLA-292, PetOutfits). 자리마다 하나씩 여럿이다. 바뀌면 지금 머리에 바로 입히고, 모델이 바뀔 때(rebuild)마다 새 머리에 다시 입힌다.
    private var outfits: [PetWornOutfit] = []
    // 무대 맞춤에서 머리 위에 늘 비워 둘 높이(펫 키에 대한 비율). 아이템 화면만 준다. 바뀌면 다시 잰다.
    var outfitRoom: CGFloat? {
        didSet { if outfitRoom != oldValue { fitted = nil } }
    }
    // 가만히 앉아 있는 펫(아이템 화면). 스스로 움직이지 않고, 끌어 돌린 각도를 저절로 되돌리지 않는다(resetSpin으로만 되돌린다).
    var still = false {
        didSet { if still != oldValue { previousMood = nil; refreshFrameRate() } }
    }
    // 되돌리기를 누른 횟수(PetSceneView.spinResets). 바뀔 때마다 한 번 되돌린다.
    var spinResets = 0
    // who는 누구의 어떤 모습이 입는지다. 같은 펫이 그대로 있는 채로 입고 벗은 것이 달라졌으면 갈아입는 연출(change)을 하고,
    // 펫이나 모습이 바뀌거나 처음 그릴 때, 크기만 고쳤을 때는 바로 입힌다.
    func dress(_ list: [PetWornOutfit], on who: String, reduced: Bool) {
        defer { dressed = who }
        guard list != outfits else { return }
        let now = Set(list.map(\.item)), before = Set(outfits.map(\.item))
        outfits = list
        changing += 1
        guard dressed == who, now != before, driving || still, !reduced, !scene.isPaused, !silhouette, !key.isEmpty, key != "egg" else { dressHead(); return }
        change(on: !now.isSubset(of: before))
    }
    private var dressed: String?

    // 옷을 갈아입는 연출(사용자 요청, 2026-12-30). 마을의 펫(VillageWorld.change)과 같은 모습이다. 구름이 몸을 덮은 사이에 옷을 바꾸고,
    // 흩어지면 새 옷을 입고 한 바퀴 돌아 서 있다. 벗을 때는 돌지 않고 구름도 적다. 자거나 들려 있거나 걷거나 날거나 먹거나 일하는 중이면 돌지 않는다.
    // 아이템 화면의 펫은 프레임 구동 없이 가만히 있으므로(still) 도는 것과 구름을 모두 장면의 동작(SCNAction)으로 한다.
    private var changing = 0
    private func change(on: Bool) {
        boost(1.6)
        let bounds = worldBounds(), number = changing
        let high = camera.camera?.orthographicScale ?? 17, aspect = stage?.aspect ?? view.map { $0.bounds.width / max(1, $0.bounds.height) } ?? 1.2
        effects.cloud(at: SCNVector3((bounds.minX + bounds.maxX) / 2, (bounds.minY + bounds.maxY) / 2, bounds.maxZ), half: CGSize(width: (bounds.maxX - bounds.minX) / 2, height: (bounds.maxY - bounds.minY) / 2), count: on ? 20 : 12,
                      room: CGRect(x: camera.position.x - high * aspect, y: camera.position.y - high, width: 2 * high * aspect, height: 2 * high))
        dropWhirl()
        if on, !keyIsWalk, !keyIsSleep, !aloft, mealID == nil, liveWork == nil, liveMood != .held {
            let round = SCNAction.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 0.6)
            round.timingMode = .easeInEaseOut
            whirl.runAction(.sequence([.wait(duration: 0.05), round]), forKey: "whirl")
        }
        // 노드는 메인 스레드에서만 붙이고 뗀다(EOLLA-325). 그새 또 갈아입었으면 나중 것만 한다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            guard let self, self.changing == number else { return }
            self.dressHead()
            if let stage = self.stage { self.fit(aspect: stage.aspect, fill: stage.fill) }
            guard on, self.driving || self.still, !self.scene.isPaused else { return }
            self.effects.burst(at: self.anchor(0.8), count: 9, distance: 4...7, size: 0.9, delay: 0.16, inset: self.halfWidth * 0.8)
        }
        // 가만히 둔 펫은 프레임 구동이 없어, 연출이 끝나면 여기서 쉬는 박자로 되돌린다.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) { [weak self] in self?.refreshFrameRate() }
    }
    // 돌던 몸을 바로 세운다. 도는 도중에 장면이 멈추면 그 각도로 굳어 있었다.
    private func dropWhirl() {
        whirl.removeAllActions()
        whirl.simdOrientation = simd_quatf(angle: 0, axis: SIMD3(0, 1, 0))
    }

    // 머리에 붙은 아이템을 모두 떼고 지금 아이템들을 앉은 모델 기준으로 만들어 붙인다. 도감 그림자와 알은 입지 않는다.
    // 아이템마다 정한 부위(PetOutfit.part, 기본 머리)에 붙인다. 목줄은 걷기 자세에서, 모자와 안경은 잠 자세에서 그 자세의 모델로 맞춘다(PetOutfits.fitsPose).
    // 흔들리는 마디(모자 끝, 방울)는 흔들림 목록(swayBobs)에 올린다. 자세를 바꿀 때마다 새로 입히므로 흔들리던 만큼을 넘겨받는다.
    // 옆으로 기운 조각(산타 모자 끝)은 flopParts에 올리고, 넘어가던 중이면 그 자리에서 이어 간다.
    private func dressHead(_ id: String? = nil) {
        releaseSway()
        for part in PetOutfits.attachParts {
            for node in parts[part]?.childNodes ?? [] where node.name == "outfit" { node.removeFromParentNode() }
        }
        // 무대 맞춤(fit)이 아이템까지 넣어 다시 측정하게 한다.
        fitted = nil
        let id = id ?? key
        guard !silhouette, !id.isEmpty, id != "egg", let base = Self.model(Self.baseID(id)) else { return }
        let pose = Self.model(id) ?? base
        for worn in outfits {
            guard let outfit = PetOutfits.find(worn.item), !PetOutfits.hidden(outfit, pose: id), let parent = parts[outfit.part] else { continue }
            let model = PetOutfits.fitsPose(outfit, pose: pose) ? pose : base
            guard let made = PetOutfits.node(outfit, base: model, size: worn.size) else { continue }
            parent.addChildNode(made.node)
            for joint in made.joints {
                guard let node = made.node.childNode(withName: joint.name, recursively: true) else { continue }
                swayBobs.append(SwayBob(key: "\(outfit.id)/\(joint.name)", node: node, tip: joint.tip, sway: joint.sway, flop: joint.flop))
            }
            for part in made.flops {
                guard let node = made.node.childNode(withName: part.name, recursively: true) else { continue }
                flopParts.append((node, part))
            }
        }
        if flop != 1 { placeFlop() }
    }

    // MARK: 치장 흔들림(EOLLA-302)
    // 모자 끝과 방울이 몸을 늦게 따라오며 살랑살랑 출렁인다(사용자 요청, 2026-12-09).
    // 마디 끝을 장면 좌표의 점 하나로 두고, 쉴 때 끝 자리로 당기는 용수철, 그 자리와의 빠르기 차이를 줄이는 감쇠,
    // 꾸준히 움직일 때 반대로 미는 바람을 준다. 값은 PetOutfits의 흔들림 성질(santaBody 등)에 있다.
    // 점은 마디 축에서 늘 같은 거리에 두고, 쉴 때 방향에서 limit보다 많이 벗어나지 못하게 막는다. 마디 노드는 쉴 때 방향을 지금 방향으로 돌린다.
    private struct SwayBob {
        // 아이템 id와 마디 이름. 다시 입혀도 같은 마디가 흔들림을 넘겨받는다.
        let key: String
        weak var node: SCNNode?
        let tip: SIMD3<Float>
        let sway: PetSway
        // tip의 x 가운데 옆으로 기운 만큼(PetSwayJoint.flop).
        let flop: Float
        // 끝의 자리와 빠르기. 장면 좌표에 바탕화면 창이 화면에서 옮겨진 만큼을 더한 좌표다.
        var point = SIMD3<Float>.zero
        var velocity = SIMD3<Float>.zero
        // 앞 프레임의 쉴 때 끝 자리와 축 자리. 처음에는 없다.
        var rest: SIMD3<Float>?
        var pivot = SIMD3<Float>.zero
        // 앞 프레임에 쉴 때 끝 자리가 움직인 빠르기. 다시 입힐 때 넘겨줄 흔들림을 이것에 대한 빠르기로 센다.
        var drift = SIMD3<Float>.zero
        // 쉴 때 자리가 한 번에 옮겨진 다음 프레임에 이어 갈 빠르기(쉴 때 자리가 움직이는 빠르기에 대한 값).
        var resume: SIMD3<Float>?
        // 축이 꾸준히 움직이는 빠르기(0.25초로 고른 값). 바람처럼 끝을 그 반대로 민다.
        var wind = SIMD3<Float>.zero
        // 노드에 마지막으로 준 끝 방향(부모 좌표). 거의 같으면 노드를 다시 쓰지 않는다.
        var shown: SIMD3<Float>?
    }
    private var swayBobs: [SwayBob] = []
    // 다시 입힐 때 넘겨줄 흔들림(쉴 때 자리에서 벗어난 만큼, 쉴 때 자리가 움직이는 빠르기에 대한 빠르기, 바람).
    private var swayCarry: [String: (offset: SIMD3<Float>, relative: SIMD3<Float>, wind: SIMD3<Float>)] = [:]
    private var swayMirror: CGFloat = 1

    // 옆으로 기운 치장이 돌아설 때 넘어가는 정도(EOLLA-385). 1이면 만든 모양, -1이면 거울에 비친 모양, 0이면 똑바로 선 모양이다.
    // 거울상이 바뀌는 프레임에 부호를 뒤집으면 보이는 자리가 그대로 이어지고, 거기서 0.4초쯤에 걸쳐 1로 돌아온다.
    private var flop: Float = 1
    private var flopSpeed: Float = 0
    private var flopParts: [(node: SCNNode, part: PetFlopPart)] = []
    private static let flopRate: Float = 14

    private func placeFlop() {
        for (node, part) in flopParts { node.simdPosition = part.position(flop: flop) }
    }

    private func stepFlop(flipped: Bool, steps: Int, step: Float) {
        // 앞 프레임에 치장이 보였을 때만 이어 간다. 멈춘 장면에서 돌아섰거나 막 입었으면 이어 갈 자리가 없다.
        if flipped, !swayCarry.isEmpty || swayBobs.contains(where: { $0.rest != nil }) {
            flop = -flop
            flopSpeed = -flopSpeed
        }
        guard flop != 1 else { return }
        for _ in 0..<steps {
            flopSpeed += (Self.flopRate * Self.flopRate * (1 - flop) - 2 * Self.flopRate * flopSpeed) * step
            flop += flopSpeed * step
        }
        if abs(1 - flop) < 1e-3, abs(flopSpeed) < 1e-2 {
            flop = 1
            flopSpeed = 0
        }
        placeFlop()
        // 마디의 쉴 때 방향이 바뀌었으므로 끝 방향이 거의 같아도 노드를 다시 쓴다.
        for index in swayBobs.indices where swayBobs[index].flop != 0 { swayBobs[index].shown = nil }
    }

    private func releaseSway() {
        swayCarry = [:]
        for bob in swayBobs {
            if let rest = bob.rest { swayCarry[bob.key] = (bob.point - rest, bob.velocity - bob.drift, bob.wind) }
        }
        swayBobs = []
        flopParts = []
    }

    // 흔들림을 멈추고 마디를 모두 쉴 때 방향으로 되돌린다. 프레임 구동을 끌 때(동작 줄이기, 그리기 멈춤) 부른다.
    private func resetSway() {
        for index in swayBobs.indices {
            swayBobs[index].node?.simdOrientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
            swayBobs[index].rest = nil
            swayBobs[index].shown = nil
            swayBobs[index].wind = .zero
        }
        swayCarry = [:]
        flop = 1
        flopSpeed = 0
        placeFlop()
    }

    // 프레임 구동(tick) 끝에서 부른다. 자세, 고개, 방향을 모두 정한 뒤라 마디의 부모 자리가 이번 프레임의 자리다.
    // 바탕화면 펫은 창을 옮겨 걷고 들려 다니므로 창이 옮겨진 만큼을 더한다. 그래야 걸을 때 끝이 뒤로 처지고 멈추면 앞으로 출렁인다.
    // 거울상이 바뀌거나(정면을 지나 돌아설 때) 창이 한 번에 멀리 옮겨지면 쉴 때 자리가 한 번에 옮겨진다. 그때는 벗어나 있던 만큼만 이어 가고 빠르기를 더하지 않는다.
    // 옆으로 기운 마디(산타 모자)는 기울기(flop)가 쉴 때 자리를 이어 주므로 거울상이 바뀌어도 하던 대로 흔들린다.
    private func stepSway(dt: CGFloat) {
        guard !swayBobs.isEmpty, dt > 0 else { return }
        let h = Float(dt)
        var shift = SIMD3<Float>.zero
        if roams, let view, let window = view.window, view.bounds.height > 0, let scale = camera.camera?.orthographicScale {
            let perPoint = Float(2 * scale / view.bounds.height)
            shift = SIMD3(Float(window.frame.origin.x) * perPoint, Float(window.frame.origin.y) * perPoint, 0)
        }
        let flipped = turn.scale.x != swayMirror
        swayMirror = turn.scale.x
        // 화면을 적게 그려도(바탕화면 30장) 같은 움직임이 되도록 240분의 1초 이하로 나눠 셈한다.
        let steps = max(1, Int((h * 240).rounded(.up)))
        let step = h / Float(steps)
        stepFlop(flipped: flipped, steps: steps, step: step)
        for index in swayBobs.indices {
            var bob = swayBobs[index]
            guard let node = bob.node, let parent = node.parent else { continue }
            let tip = SIMD3(bob.tip.x + bob.flop * (flop - 1), bob.tip.y, bob.tip.z)
            let world = parent.simdWorldTransform
            let linear = simd_float3x3(SIMD3(world.columns.0.x, world.columns.0.y, world.columns.0.z),
                                       SIMD3(world.columns.1.x, world.columns.1.y, world.columns.1.z),
                                       SIMD3(world.columns.2.x, world.columns.2.y, world.columns.2.z))
            let origin = SIMD3(world.columns.3.x, world.columns.3.y, world.columns.3.z) + shift
            let pivot = origin + linear * node.simdPosition
            let rest = origin + linear * (node.simdPosition + tip)
            let length = simd_length(rest - pivot)
            guard length > 0.01 else { continue }
            var restVelocity = SIMD3<Float>.zero
            if let before = bob.rest, !flipped || bob.flop != 0, simd_length(rest - before) < max(12, 900 * h) {
                restVelocity = (rest - before) / h
                if let resume = bob.resume {
                    bob.velocity = restVelocity + resume
                    bob.resume = nil
                }
                let pivotVelocity = (pivot - bob.pivot) / h
                // 걸음마다 통통 튀는 움직임이나 빠르게 돌아서는 움직임은 거르고, 바탕화면을 걷거나 끌려다니는 꾸준한 움직임만 남긴다.
                // 공기 저항을 끝의 빠르기에 그대로 걸면 걸음의 들썩임과 돌아서기까지 키워 끝이 한계까지 튕겼다.
                bob.wind += (pivotVelocity - bob.wind) * min(1, h / 0.25)
                let w = 2 * Float.pi * bob.sway.frequency
                let k = w * w, c = 2 * bob.sway.damping * w
                var p = bob.point, v = bob.velocity
                for s in 1...steps {
                    let f = Float(s) / Float(steps)
                    let target = before + (rest - before) * f
                    let center = bob.pivot + (pivot - bob.pivot) * f
                    v += (k * (target - p) - c * (v - restVelocity) - bob.sway.drag * bob.wind) * step
                    p += v * step
                    let arm = p - center
                    let reach = simd_length(arm)
                    if reach > 1e-5 {
                        let direction = arm / reach
                        p = center + direction * length
                        v -= direction * simd_dot(v - pivotVelocity, direction)
                    }
                }
                bob.point = p
                bob.velocity = v
            } else {
                // 처음이거나 쉴 때 자리가 한 번에 옮겨졌다. 벗어나 있던 만큼(처음이면 앞 자세에서 넘겨받은 흔들림)에서 이어 간다.
                // 빠르기는 다음 프레임에 쉴 때 자리가 움직이는 빠르기를 알고 나서 맞춘다(resume). 거울상이 바뀐 프레임의 빠르기를
                // 그대로 두면 몸이 뒤집혀 반대로 움직이는 쉴 때 자리와 크게 어긋나, 돌아설 때마다 끝이 한계까지 튕겼다.
                if let before = bob.rest {
                    bob.point = rest + (bob.point - before)
                    bob.resume = flipped ? .zero : bob.velocity - bob.drift
                } else {
                    let carry = swayCarry.removeValue(forKey: bob.key)
                    bob.point = rest + (carry?.offset ?? .zero)
                    bob.resume = carry?.relative ?? .zero
                    bob.wind = carry?.wind ?? .zero
                }
                bob.velocity = .zero
            }
            bob.drift = restVelocity
            let resting = (rest - pivot) / length
            var direction = bob.point - pivot
            let reach = simd_length(direction)
            direction = reach > 1e-5 ? direction / reach : resting
            if simd_dot(direction, resting) < cos(bob.sway.limit) {
                // 너무 기울면 limit에서 멈추고, 그쪽으로 가던 기운은 반만 남긴다.
                let axis = simd_cross(resting, direction)
                direction = simd_length(axis) > 1e-6 ? simd_quatf(angle: bob.sway.limit, axis: simd_normalize(axis)).act(resting) : resting
                bob.velocity = restVelocity + (bob.velocity - restVelocity) * 0.5
            } else if simd_distance(direction, resting) < 1e-4, simd_length(bob.velocity - restVelocity) < 1e-3 {
                // 다 멈추면 쉴 때 자리에 맞춘다. 0에 끝없이 다가가며 매 프레임 노드를 다시 쓰지 않는다.
                direction = resting
                bob.velocity = restVelocity
            }
            bob.point = pivot + direction * length
            bob.rest = rest
            bob.pivot = pivot
            let shown = simd_normalize(linear.inverse * direction)
            if bob.shown.map({ simd_distance($0, shown) > 2e-4 }) ?? true {
                node.simdOrientation = simd_quatf(from: simd_normalize(tip), to: shown)
                bob.shown = shown
            }
            swayBobs[index] = bob
        }
    }

    // 지금 모델을 팔레트 색으로 칠한다. 색이나 모델이 바뀌었을 때만 다시 칠한다.
    private func applyPaint() {
        let (color, rare) = paint
        if silhouette {
            guard palette != "silhouette" else { return }
            for material in materials.values {
                material.lightingModel = .constant
                material.diffuse.contents = Self.silhouetteColor
                material.emission.contents = NSColor.black
            }
            palette = "silhouette"
            return
        }
        parts["badge"]?.isHidden = !color.hasPrefix("paid:")
        if palette != color + String(rare) {
            let tint = PetTint(color, tone: Self.model(key)?.tone, coat: Self.model(key)?.coat)
            for (slot, material) in materials {
                let diffuse = tint.color(slot: slot, egg: key == "egg", rare: rare)
                material.diffuse.contents = diffuse
                let lift = PetTint.glow(slot: slot)
                material.emission.contents = lift > 0 ? diffuse.blended(withFraction: 1 - lift, of: .black) : NSColor.black
            }
            shade = (tint.ground, tint.belly)
            propGround.light?.color = tint.ground
            shadeGround()
            palette = color + String(rare)
        }
    }


    // 모델의 앞뒤 끝, 그림자 크기, 세웠을 때 머리를 옮길 거리. 블록 수천 개를 훑어야 해서 모델마다 한 번만 잰다.
    // 자세가 바뀔 때마다(들기, 놓기, 걷기 시작) 다시 재면 그 프레임이 늦는다.
    private struct Shape {
        var back: CGFloat = 0, front: CGFloat = 0, shadowHalf: CGFloat = 6, neck = SCNVector3Zero
        // 몸통 블록이 빈틈없이 채운 가장 큰 상자(몸통 부위 좌표). 자세를 이을 때 다른 몸통을 이 안에 숨긴다(beginMorph).
        var core: (lo: SIMD3<Float>, hi: SIMD3<Float>)?
        // 다리(legs 순서)마다 관절에서 발바닥까지의 길이와 발의 가로 자리. 걸음 폭을 정한다(footing).
        var feet: [(length: CGFloat, x: CGFloat)] = []
        // 엉덩이: 꼬리를 뺀 몸의 뒤 끝까지 거리와 몸통 반너비. 달릴 때 날리는 블록이 나오는 자리다(trail).
        var rump: (back: CGFloat, half: CGFloat) = (6, 4)
        // 들림 자세(-hold)에서 옆구리로 늘어뜨린 꼬리를 몸 가운데로 넘길 때 돌릴 각도와 옮길 거리(tuckTail). 가운데 줄에 있는 꼬리는 없다.
        var hang: (turn: CGFloat, shift: CGFloat)?
    }
    private static var shapes: [String: Shape] = [:]
    private static func shape(of model: VoxelModel) -> Shape {
        if let known = shapes[model.id] { return known }
        var shape = Shape()
        shape.back = CGFloat(model.cells.map { $0.p[2] - $0.s[2] / 2 }.min() ?? 0)
        shape.front = CGFloat(model.cells.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 0)
        // 그림자는 발이 닿는 바닥 자리(바닥에서 2.5칸 안, 꼬리 제외)만큼만 깐다. 모델 전체로 재면 옆으로 긴 꼬리 때문에
        // 몸보다 훨씬 넓은 회색 띠가 깔려 거슬렸다(사용자 의견 "그림자가 신경 쓰인다", 2026-11-13).
        // 새는 가는 다리로 서므로 배 아래쪽까지 센다. 2.5칸으로만 자르면 다리가 긴 어른은 발만 남아 꼬마보다 그림자가 작았다.
        let ground: Float = model.gait == "hop" ? max(2.5, (model.pivots["legBL"]?[1] ?? 0) + 1.1) : 2.5
        let foot = model.cells.filter { $0.p[1] < ground && $0.part != "tail" }
        let base = foot.isEmpty ? model.cells : foot
        let across = CGFloat(base.map { abs($0.p[0]) + $0.s[0] / 2 }.max() ?? 0) * 2
        let depth = CGFloat((base.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 0) - (base.map { $0.p[2] - $0.s[2] / 2 }.min() ?? 0))
        shape.shadowHalf = max(3, max(across, depth) * 0.5)
        // 머리를 관절에서 headTurn만큼 돌렸을 때, 머리 아래 끝이 몸통 앞 끝에 한 칸 겹치고 두께의 가운데가 몸통과 맞도록 옮길 거리를 잰다.
        let torso = model.cells.filter { $0.part == "body" }
        let head = model.cells.filter { $0.part == "head" }
        if let pivot = model.pivots["head"], !torso.isEmpty, !head.isEmpty {
            let angle = Float(headTurn)
            var low = Float.infinity, near = Float.infinity, far = -Float.infinity
            for cell in head {
                for dy in [-0.5, 0.5] as [Float] {
                    for dz in [-0.5, 0.5] as [Float] {
                        let y = cell.p[1] + dy * cell.s[1] - pivot[1], z = cell.p[2] + dz * cell.s[2] - pivot[2]
                        low = min(low, pivot[2] + y * sin(angle) + z * cos(angle))
                        let depth = pivot[1] + y * cos(angle) - z * sin(angle)
                        near = min(near, depth)
                        far = max(far, depth)
                    }
                }
            }
            let front = torso.map { $0.p[2] + $0.s[2] / 2 }.max() ?? 0
            let bottom = torso.map { $0.p[1] - $0.s[1] / 2 }.min() ?? 0, top = torso.map { $0.p[1] + $0.s[1] / 2 }.max() ?? 0
            // 들림 자세(-hold)는 머리를 화면 쪽으로 한 칸 반 내민다. 머리와 몸이 같은 면에 붙어 한 덩어리로 보였다(2026-11-22, 사용자 점검).
            let forward: Float = model.id.hasSuffix("-hold") ? 1.5 : 0
            shape.neck = SCNVector3(0, CGFloat((bottom + top) / 2 - (near + far) / 2 - forward), CGFloat(front - 1 - low))
        }
        shape.core = coreBox(torso, pivot: model.pivots["body"] ?? [0, 0, 0])
        let trunk = model.cells.filter { $0.part == "body" || $0.part.hasPrefix("leg") }
        if !trunk.isEmpty {
            shape.rump = (CGFloat(-(trunk.map { $0.p[2] - $0.s[2] / 2 }.min() ?? 0)), CGFloat(torso.map { $0.p[0] + $0.s[0] / 2 }.max() ?? 4))
        }
        for name in legs {
            let leg = model.cells.filter { $0.part == name }
            guard let pivot = model.pivots[name], let sole = leg.map({ $0.p[1] - $0.s[1] / 2 }).min() else { continue }
            let xs = leg.map(\.p[0])
            shape.feet.append((CGFloat(pivot[1] - sole), CGFloat((xs.min() ?? 0) + (xs.max() ?? 0)) / 2))
        }
        if model.id.hasSuffix("-hold"), let pivot = model.pivots["tail"] { shape.hang = hang(model.cells.filter { $0.part == "tail" }, pivot: pivot) }
        shapes[model.id] = shape
        return shape
    }

    // 옆구리로 늘어뜨린 꼬리를 뿌리를 축으로 돌리고 옮겨, 꼬리 칸을 지나는 직선(가로를 앞뒤 자리로 맞춘 최소 제곱 직선)이 몸 가운데 줄(x = 0)에 오게 하는 값.
    // 그 자리에서는 좌우가 거의 같아 거울상을 바꿔도 튀지 않는다.
    private static func hang(_ tail: [VoxelModel.Cell], pivot: [Float]) -> (turn: CGFloat, shift: CGFloat)? {
        guard !tail.isEmpty else { return nil }
        let count = Float(tail.count)
        let x = tail.reduce(0) { $0 + $1.p[0] } / count, z = tail.reduce(0) { $0 + $1.p[2] } / count
        guard !centered(SIMD3(x, 0, z)) else { return nil }
        let across = tail.reduce(0) { $0 + ($1.p[0] - x) * ($1.p[2] - z) }, along = tail.reduce(0) { $0 + ($1.p[2] - z) * ($1.p[2] - z) }
        let angle = -atan2(across, max(along, 0.001))
        let line = pivot[0] + (x - pivot[0]) * cos(angle) + (z - pivot[2]) * sin(angle)
        return (CGFloat(angle), CGFloat(-line))
    }

    // 블록이 빈틈없이 채운 가장 큰 상자(피벗 기준 좌표). 1칸 크기의 반듯한 블록만 센다.
    // (y, z) 범위마다 x로 이어진 꽉 찬 단면 수를 세어 부피가 가장 큰 것을 고른다. 어른 바다거북 몸통도 1ms 안쪽이다.
    nonisolated private static func coreBox(_ cells: [VoxelModel.Cell], pivot: [Float]) -> (lo: SIMD3<Float>, hi: SIMD3<Float>)? {
        var points: [SIMD3<Int32>] = []
        points.reserveCapacity(cells.count)
        for cell in cells where cell.r == nil && cell.s.count == 3 && cell.s.allSatisfy({ $0 >= 0.999 }) && cell.p.count == 3 {
            let p = SIMD3<Float>(cell.p[0], cell.p[1], cell.p[2])
            let rounded = p.rounded(.toNearestOrAwayFromZero)
            guard simd_reduce_max(simd_abs(p - rounded)) < 0.001 else { continue }
            points.append(SIMD3<Int32>(rounded))
        }
        guard let first = points.first, pivot.count == 3 else { return nil }
        var low = first, high = first
        for p in points {
            low = simd_min(low, p)
            high = simd_max(high, p)
        }
        let nx = Int(high.x - low.x) + 1, ny = Int(high.y - low.y) + 1, nz = Int(high.z - low.z) + 1
        guard nx * ny * nz <= 200_000 else { return nil }
        // x 단면마다 (y, z) 누적 합. 칸 (y, z)의 값은 그 단면에서 y 이하, z 이하인 블록 수다.
        let row = nz + 1, slice = (ny + 1) * row
        var sums = [Int32](repeating: 0, count: nx * slice)
        for p in points {
            sums[Int(p.x - low.x) * slice + (Int(p.y - low.y) + 1) * row + Int(p.z - low.z) + 1] = 1
        }
        for x in 0..<nx {
            for y in 1...ny {
                for z in 1...nz {
                    let i = x * slice + y * row + z
                    sums[i] += sums[i - row] + sums[i - 1] - sums[i - row - 1]
                }
            }
        }
        var best = 0
        var found = (x0: 0, x1: 0, y0: 0, y1: 0, z0: 0, z1: 0)
        for y0 in 0..<ny {
            for y1 in y0..<ny {
                for z0 in 0..<nz {
                    for z1 in z0..<nz {
                        let area = (y1 - y0 + 1) * (z1 - z0 + 1)
                        guard area * nx > best else { continue }
                        var run = 0
                        for x in 0..<nx {
                            let base = x * slice
                            let count = sums[base + (y1 + 1) * row + z1 + 1] - sums[base + y0 * row + z1 + 1] - sums[base + (y1 + 1) * row + z0] + sums[base + y0 * row + z0]
                            run = Int(count) == area ? run + 1 : 0
                            if run * area > best {
                                best = run * area
                                found = (x - run + 1, x, y0, y1, z0, z1)
                            }
                        }
                    }
                }
            }
        }
        guard best > 0 else { return nil }
        let origin = SIMD3<Float>(Float(low.x), Float(low.y), Float(low.z)) - SIMD3(pivot[0], pivot[1], pivot[2])
        let lo = origin + SIMD3(Float(found.x0), Float(found.y0), Float(found.z0)) - 0.5
        let hi = origin + SIMD3(Float(found.x1), Float(found.y1), Float(found.z1)) + 0.5
        return (lo, hi)
    }

    // 날씨는 기분 및 자세와 별개로 유지해 들기와 먹기에도 끊기지 않는다.
    func updateWeather(_ weather: PetWeather?, reduced: Bool) {
        let next: PetWeather? = reduced ? nil : (weather == .rain || weather == .snow ? weather : nil)
        guard shownWeather != next else { return }
        shownWeather = next
        defer { refreshFrameRate() }
        guard let next else { effects.stopWeather(); return }
        // 범위는 꼬리를 뺀 머리와 몸으로 잡는다. 꼬리가 한쪽으로 길게 뻗으면 비가 그쪽으로 치우쳤다.
        // 갈매기는 엎드려 자는 동안 내리기 시작해도 일어섰을 때 머리 위에서 내리게 선 자세로 잡는다.
        let bounds = worldBounds(excludingTail: true, settled: gull != nil)
        effects.weather(next == .rain ? .rain : .snow,
                        // 독수리가 맥북에 올라서 있어도 비는 바닥까지 내린다.
                        centerX: (bounds.minX + bounds.maxX) / 2, floor: bounds.minY - tread.height,
                        top: bounds.maxY + 6, halfWidth: (bounds.maxX - bounds.minX) / 2 + 4, z: bounds.maxZ + 2)
    }

    // 자세가 바뀌거나 돌아선 뒤 비와 눈을 몸 가운데로 다시 맞춘다.
    private func recenterWeather() {
        guard shownWeather != nil else { return }
        let bounds = worldBounds(excludingTail: true, settled: gull != nil)
        effects.recenterWeather((bounds.minX + bounds.maxX) / 2)
    }

    // 자세 모델이 바뀌는 순간(앉기, 걷기, 잠, 들림) 머리가 한 프레임에 2에서 9칸 튀었다(2026-11-16 측정).
    // 새 모델의 머리를 이전 머리 자리에 맞춰 놓고(swapOffset) 0.2초쯤에 걸쳐 제자리로 미끄러지게 한다.
    private var swapOffset = SCNVector3Zero

    // 남은 머리 이어 주기는 프레임 구동이 줄여 없앤다. 그리기를 멈추기 직전에 남아 있으면 멈춘 동안 그대로 굳는다.
    // 푹 잠드는 순간 앉은 모델이 잠 모델로 바뀌고 같은 틱에 그리기도 멈춰서(PetStore.renderRest, 화면 자동 끄기가 10분이면
    // 화면이 꺼지는 순간과 겹친다), 자는 펫이 그림자 위로 7칸 넘게 뜬 채 자고 있었다(EOLLA-261, 실기 재현). 멈출 때 제자리에 내려놓는다.
    private func settleSwap() {
        guard swapOffset.x != 0 || swapOffset.y != 0 else { return }
        swapOffset = SCNVector3Zero
        sway.position = SCNVector3(walkNudge, raise + lift, 0)
    }

    // 화면에 보이는 머리(drawn)는 presentation으로 측정한다. 방금 만든 머리는 아직 그린 적이 없어 presentation이 비어 있을 때가 있으므로 노드 값으로 측정한다.
    // 전에는 둘 다 presentation으로 측정해, 아기와 꼬마를 들어 올리거나 다음 단계로 자라는 프레임에 몸이 위로 최대 11칸 튀었다 내려왔다(EOLLA-392).
    private func headPoint(drawn: Bool) -> SCNVector3? {
        guard let head = parts["head"], let (lo, hi) = head.geometry?.boundingBox else { return nil }
        let mid = SCNVector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2)
        return (drawn ? head.presentation : head).convertPosition(mid, to: sway.parent ?? scene.rootNode)
    }

    // 앞 프레임에 보이던 머리 자리와, 그때 먹으러 걸어가느라 창 안에서 옮겨져 있던 거리(turn). 프레임마다 처음 온 갱신(update, endMeal)이 몸을 바꾸기 전에 적고 tick이 지운다.
    // 한 프레임에 갱신이 두 번 오면(걷기를 멈추자마자 들림) 앞 갱신이 만든 머리는 아직 그린 적이 없어 측정할 수 없다.
    // SceneKit은 갱신이 끝나기 전에 새 값을 presentation으로 옮길 때도 있어, 자세를 되돌린 뒤에 측정하면 가끔 보이던 자리가 아니었다.
    private var seenHead: (point: SCNVector3, walked: CGFloat)?
    private func noteHead() {
        guard seenHead == nil, driving, !scene.isPaused else { return }
        seenHead = headPoint(drawn: true).map { ($0, turn.presentation.position.x) }
    }

    // 새 몸의 머리를 맞출 자리. 먹으러 걸어간 거리를 방금 창에 넘겼으면(endMeal) 그만큼은 창이 옮기므로 뺀다.
    // 전에는 먹으러 가던 펫을 들어 올리면 창과 몸이 둘 다 옮겨져 옆으로 최대 3칸 튀었다 돌아왔다(EOLLA-392).
    private func headTarget() -> SCNVector3? {
        noteHead()
        guard let seen = seenHead else { return nil }
        return SCNVector3(seen.point.x + turn.position.x - seen.walked, seen.point.y, seen.point.z)
    }

    // 지금 몸의 머리를 앞 프레임에 보이던 자리(before)에 맞춘다. 맞추느라 옮긴 만큼(swapOffset)은 프레임 구동이 0.2초쯤에 걸쳐 없앤다.
    private func keepHead(at before: SCNVector3) {
        guard let after = headPoint(drawn: false) else { return }
        let dx = before.x - after.x, dy = before.y - after.y
        // 너무 멀면(알에서 깨기 등) 맞추지 않는다.
        guard hypot(dx + swapOffset.x, dy + swapOffset.y) < 14 else { return }
        swapOffset.x += dx
        swapOffset.y += dy
        sway.position = SCNVector3(swapOffset.x + walkNudge, raise + lift + swapOffset.y, 0)
    }

    // 다른 펫으로 바꿀 때(펫 바꾸기): 지금 펫이 반짝이며 줄어 사라지고 새 펫이 같은 자리에 톡 튀어나온다(docs/feature-friends.md 5절).
    // 장면은 펫 기록 id와 모습(PetRecord.sceneKey)이 바뀐 것으로 안다. 처음 그릴 때와 움직임 줄이기에서는 바로 바뀐다.
    private var shownPet: String?
    private var switching = false
    func switchPet(_ id: String?, reduced: Bool) {
        defer { shownPet = id }
        guard let id, let old = shownPet, old != id, driving, !reduced else { return }
        switching = true
        boost(1.2)
    }

    // 오므라들며 사라지는 중인 앞 모델(알 껍질이나 앞 펫). 연출 도중 장면이 멈추면 settleTransitions가 바로 지운다.
    private var leaving: [SCNNode] = []

    // 장면을 멈추기 직전에 부른다. 멈춘 장면에서는 동작이 진행되지 않아, 연출 도중의 모습(줄어드는 앞 모델, 작게 줄인 새 모델, 환한 빛)이
    // 다시 움직일 때까지 그대로 남는다. 관리 창이 뒤에 있을 때 부화하면 알과 아기가 겹친 채 멈춰 보였다(EOLLA-30). 끝난 모습으로 바로 옮긴다.
    private func settleTransitions() {
        effects.clearBursts()
        dropWhirl()
        let busy = !leaving.isEmpty || body.action(forKey: "arrive") != nil || body.action(forKey: "popIn") != nil
        guard busy else { return }
        for node in leaving { node.removeAllActions(); node.removeFromParentNode() }
        leaving.removeAll()
        if body.action(forKey: "arrive") != nil || body.action(forKey: "popIn") != nil {
            body.removeAction(forKey: "arrive")
            body.removeAction(forKey: "popIn")
            body.scale = SCNVector3(1, 1, 1)
        }
        glow.light?.removeAnimation(forKey: "glow")
        effects.clear(preservingWeather: true)
    }

    // MARK: 자세 이어 주기
    // 자세 모델이 바뀌는 순간(걷다가 앉기, 앉았다 일어나 걷기, 깨어나 앉기, 앉았다 잠들기, 들렸다 내려앉기) 앞 모델에서 보이던 부위를
    // 새 모델의 같은 부위로 이어 옮긴다. 전에는 앉을 때만 이어 주고 먹으러 일어서거나 돌아다니기 시작할 때는 한 프레임에 바꿨다.
    // 앉는 동안에도 걷던 몸통을 0.7 지점에서 앉은 몸통으로 한 프레임에 바꾸고, 꼬리는 머리 위로 휘돌아 넘어갔다
    // (2026-12-09 실제 시각 렌더링으로 측정, 한 프레임에 몸통이 50에서 105px, 꼬리가 200px 가까이 튐).
    // 1. 머리와 앞발(앉은 팔과 걷는 앞다리)은 앞 부위의 자리, 기울기, 크기에서 새 자리로 옮긴다.
    // 2. 몸통은 둘을 같이 둔다. 새 몸통은 앞 몸통 안쪽 상자(Shape.core)에 숨은 크기에서 커지고, 앞 몸통은 새 몸통 안쪽 상자로 줄어 사라진다.
    //    처음에는 새 몸통이, 끝에는 앞 몸통이 다른 몸통 안에 숨어 있어 바꾸는 순간이 보이지 않는다. 반투명하게 겹치면 블록 안쪽 면이 비친다.
    // 3. 꼬리도 둘을 같이 두고 뿌리를 축으로 옆으로만 돌린다. 앞 꼬리는 줄고 새 꼬리는 자란다. 위아래로 같이 돌리면 머리 위로 넘어갔다.
    // 4. 짝이 없는 앞 부위(앉을 때의 뒷다리, 잠들 때의 팔)는 새 몸통 안으로 접혀 들어가고, 짝이 없는 새 부위(일어설 때의 뒷다리)는 앞 몸통 안에서 펴져 나온다.
    //    전에는 고양이와 강아지만 뒷다리를 접어서 도마뱀과 바다거북은 앉는 순간 뒷다리가 사라졌다.
    // 계산은 bounce 좌표(거울상과 숨쉬기를 뺀 펫 모델 좌표)에서 한다. 새 부위는 관절 노드에 담아 옮기고, 끝나면 몸에 바로 붙인다.
    // 블록 캐릭터답게 짧게 잇는다(EOLLA-304). 걷다 앉을 때 0.2초, 일어설 때 0.16초에 자세를 바꾸고 몸 전체가 통 눌렸다 펴진다(plopSquash).
    // 잠들 때와 깰 때는 0.42초와 0.32초로 조금 느리고 작게 눌린다. 전에는 앉기에 0.58에서 0.78초를 들여 뒷다리를 접고 몸통을 숙이는
    // 중간 모습이 다 보여 사실적인 동물처럼 보였다(사용자 제보).
    // 먹이 연출에서 먹이로 일어서고 다 먹고 앉을 때는 잇지 않고 처음처럼 모델을 바로 바꾼다(startMeal, endMeal, EOLLA-306).

    // 이동, 회전, 축 크기로 나눈 변환. 두 자세 사이를 이을 때 셋을 따로 섞는다.
    private struct MorphPose {
        var t: SIMD3<Float>
        var r: simd_quatf
        var s: SIMD3<Float>

        init(t: SIMD3<Float>, r: simd_quatf = simd_quatf(real: 1, imag: .zero), s: SIMD3<Float> = SIMD3(repeating: 1)) {
            self.t = t
            self.r = r
            self.s = s
        }

        // 회전과 축 크기로 된 행렬에서 읽는다. 부모의 고르지 않은 크기(숨쉬기) 때문에 생기는 작은 기울어짐은 버린다.
        init(_ m: simd_float4x4) {
            let c0 = SIMD3<Float>(m.columns.0.x, m.columns.0.y, m.columns.0.z)
            let c1 = SIMD3<Float>(m.columns.1.x, m.columns.1.y, m.columns.1.z)
            let c2 = SIMD3<Float>(m.columns.2.x, m.columns.2.y, m.columns.2.z)
            let x = simd_length(c0) > 1e-6 ? simd_normalize(c0) : SIMD3<Float>(1, 0, 0)
            let side = c1 - simd_dot(c1, x) * x
            let y = simd_length(side) > 1e-6 ? simd_normalize(side) : SIMD3<Float>(0, 1, 0)
            let z = simd_cross(x, y)
            t = SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z)
            r = simd_normalize(simd_quatf(simd_float3x3(x, y, z)))
            s = SIMD3(simd_length(c0), simd_length(c1), simd_dot(c2, z))
        }

        var matrix: simd_float4x4 {
            var m = simd_float4x4(r)
            m.columns.0 *= s.x
            m.columns.1 *= s.y
            m.columns.2 *= s.z
            m.columns.3 = SIMD4(t.x, t.y, t.z, 1)
            return m
        }

        // 부위 좌표에서 먼저 상자 맞춤(축 크기와 이동)을 하고 이 변환을 하는 변환.
        func fitted(_ fit: (t: SIMD3<Float>, s: SIMD3<Float>)) -> MorphPose {
            MorphPose(t: t + r.act(s * fit.t), r: r, s: s * fit.s)
        }

        static func mix(_ a: MorphPose, _ b: MorphPose, _ w: Float) -> MorphPose {
            MorphPose(t: simd_mix(a.t, b.t, SIMD3(repeating: w)), r: simd_slerp(a.r, b.r, w), s: simd_mix(a.s, b.s, SIMD3(repeating: w)))
        }
    }

    private struct MorphTrack {
        // 옮기는 노드. 새 부위면 그 부위를 담은 관절, 앞 부위면 그 부위 노드 자체다.
        let node: SCNNode
        // 새 부위의 피벗(몸 좌표). 관절 변환은 부위 자세에서 피벗만큼 되돌린 것이다. 앞 부위면 nil이다.
        let pivot: SIMD3<Float>?
        let from: MorphPose
        let to: MorphPose
        let delay: Float
        // 꼬리: 앞 꼬리가 뻗은 옆 방향에서 새 꼬리가 뻗은 옆 방향을 뺀 각도. 있으면 뿌리를 축으로 옆으로 돌리며 크기를 바꾼다.
        var sweep: Float? = nil
        // 꼬리: 돌아서느라 꼬리를 넘길 때 이 꼬리를 몸 바로 뒤로 보내는 각도(tuckAngle, 처음 방향 기준).
        var back: Float = 0
        // 보이는 진행 구간(0에서 1). 잠들고 깰 때 머리를 이어 주는 도중에 앞 머리에서 새 머리로 바꿔 보인다.
        var shown: (from: Float, to: Float)? = nil
        // 앞 부위가 대신 보이는 새 부위의 이름. 새 부위가 숨은 동안 그 자리를 잡을 때(captureMorph) 쓰고, 새 부위의 각도를 같이 받는다.
        var part: String? = nil
    }

    private var morphTracks: [MorphTrack] = []
    private var morphAt: CFTimeInterval = 0
    private var morphDuration: Float = 0
    // 자세를 바꾸며 몸 전체(sway)가 눌렸다 펴지는 것. 앉기(sit)와 눕기(lie)는 눌렸다가 살짝 튀어 오르고,
    // 일어서기(stand)와 깨어 앉기(rise)는 늘어났다가 살짝 내려앉는다. 줄어드는 사인 곡선이라 0에서 시작해 0으로 잦아든다.
    private enum Plop { case sit, stand, lie, rise }
    private var plop: (at: CFTimeInterval, kind: Plop)?

    private func plopSquash(_ now: CFTimeInterval) -> CGFloat {
        guard let plop else { return 1 }
        let u = CGFloat(now - plop.at)
        // 세기(위아래 비율), 줄어드는 시간 상수, 한 번 눌렸다 펴지는 주기(초).
        let (amount, decay, period): (CGFloat, CGFloat, CGFloat) = switch plop.kind {
        case .sit: (-0.16, 0.13, 0.34)
        case .stand: (0.1, 0.12, 0.3)
        case .lie: (-0.07, 0.22, 0.6)
        case .rise: (0.06, 0.2, 0.5)
        }
        guard u > 0, u < decay * 6 else {
            if u >= decay * 6 { self.plop = nil }
            return 1
        }
        return 1 + amount * exp(-u / decay) * sin(2 * .pi * u / period)
    }

    // 앞 자세. 부위 노드와 화면에 보이던 변환(bounce 좌표)을 모델을 바꾸기 전에 잡아 둔다.
    // 앞 모델을 장면에서 뗀 뒤에는 presentation 값을 믿을 수 없다. 전에는 뗀 뒤에 읽어 헤엄치던 바다거북이 앉는 순간 바닥으로 20에서 30px 떨어졌다.
    private struct MorphSource {
        let key: String
        let nodes: [String: SCNNode]
        let seen: [String: simd_float4x4]
        // 이어 주던 도중에 다시 바뀌면 아직 보이던 앞 부위들. 새 몸통 안으로 마저 접어 넣는다.
        let extras: [(node: SCNNode, seen: simd_float4x4)]
    }

    private static let morphParts = ["body", "head", "tail", "armL", "armR", "legFL", "legFR", "legBL", "legBR"]
    // 앉은 팔과 걷는 앞다리는 같은 부위로 본다.
    private static let morphPartner = ["armL": "legFL", "armR": "legFR", "legFL": "armL", "legFR": "armR"]

    // 같은 펫의 자세끼리만 잇는다. 들어 올리는 순간(들림 자세로 바뀔 때)은 손에 바로 붙어야 하므로 잇지 않는다.
    // 갈매기는 자세마다 부위가 같아 이어 줄 것이 없다(rebuild).
    private func canMorph(into id: String) -> Bool {
        guard gull == nil, driving, !scene.isPaused, !switching, !arriving, !key.isEmpty, key != "egg", key != id else { return false }
        let base = Self.baseID(id)
        guard Self.baseID(key) == base else { return false }
        // 새는 앉은 몸과 뛰는 몸을 함께 쓰므로(sharesBody) 잠든 몸과만 잇는다. 뛰다 바로 잠들 때도 잇는다.
        if sharesBody(id) { return false }
        if id == base { return true }
        return id == base + "-walk" && key == base || id == base + "-sleep" && (key == base || keyFlies)
    }

    private func captureMorph() -> MorphSource {
        // 숨쉬기 노드(bounce) 좌표로 잡는다. 새 몸도 같은 노드 아래에 붙으므로 그때의 숨과 웅크림이 두 번 곱해지지 않는다.
        let inverse = bounce.presentation.simdWorldTransform.inverse
        // 들린 몸도 보이던 자세 그대로 잡는다. 놓으면 바닥에 닿을 때까지 몸을 눕힌 뒤 바꾸므로(tick의 dropping) 네 발로 선 자세에서 잇는다.
        // 전에는 세우기 전 자세를 따로 만들어 이었는데, 놓는 순간 바로 바꿔 세운 몸이 한 프레임에 누웠다.
        var seen: [String: simd_float4x4] = [:]
        var nodes = parts
        for name in Self.morphParts {
            guard let node = parts[name], !node.isHidden, node.geometry != nil else { continue }
            // 잠들거나 깨는 앞쪽 절반에는 새 머리가 숨고 앞 머리가 보인다. 보이는 쪽을 잡는다.
            if node.parent?.isHidden == true {
                guard let stand = morphTracks.first(where: { $0.part == name && !$0.node.isHidden }) else { continue }
                nodes[name] = stand.node
                seen[name] = inverse * stand.node.presentation.simdWorldTransform
                continue
            }
            seen[name] = inverse * node.presentation.simdWorldTransform
        }
        let extras = morphTracks.filter { $0.pivot == nil && $0.part == nil && !$0.node.isHidden }.map { ($0.node, inverse * $0.node.presentation.simdWorldTransform) }
        return MorphSource(key: key, nodes: nodes, seen: seen, extras: extras)
    }

    private func finishMorph() {
        guard !morphTracks.isEmpty else { return }
        for track in morphTracks {
            // 새 부위는 관절에서 꺼내 몸에 바로 붙인다(자리는 피벗 그대로다). 앞 부위는 뗀다.
            if track.pivot != nil, let node = track.node.childNodes.first { body.addChildNode(node) }
            track.node.removeFromParentNode()
        }
        morphTracks.removeAll()
    }

    // 이어 줄 앞 부위를 앞 몸이 장면에 있는 동안 먼저 뗀다. 앞 몸을 떼기 전에 부른다(rebuild).
    // SceneKit은 장면 안의 변경은 모아 두었다가 커밋할 때 하고, 장면 밖 노드의 변경은 그 자리에서 바로 한다. 자세를 잇는 도중(0.16초에서 0.42초)에
    // 자세가 또 바뀌면 finishMorph가 부위를 몸에 도로 붙이는 일은 아직 밀려 있는데, 앞 몸을 뗀 뒤에 그 부위를 새 몸으로 옮기면 떼기만 먼저 실행된다.
    // 그러면 한 노드가 두 부모에 붙어(child is already inserted in a tree) 장면 트리가 어긋나고 다음 커밋에서 앱이 죽었다(EOLLA-325, macOS 27.0 VM에서 재현).
    private func detach(_ source: MorphSource) {
        for name in Self.morphParts where source.seen[name] != nil { source.nodes[name]?.removeFromParentNode() }
        for extra in source.extras { extra.node.removeFromParentNode() }
    }

    private func beginMorph(from source: MorphSource, id: String) {
        finishMorph()
        guard let model = Self.model(id) else { return }
        let dog = id.hasPrefix("dog-")
        let standing = id.hasSuffix("-walk")
        let kind: Plop = standing ? .stand : id.hasSuffix("-sleep") ? .lie : source.key.hasSuffix("-sleep") ? .rise : .sit
        // 거북이 잠들고 깰 때: 등딱지는 그대로 두고 머리와 팔다리가 제 구멍으로 쏙(0.22초) 들어가고 쏙(0.26초) 나온다. 그때 등딱지가 살짝 눌렸다 튄다(plop).
        // 다른 종처럼 몸을 새 몸 상자에 맞춰 줄이면 등딱지째 쪼그라들었다 커져 보였고, 0.7초에 천천히 빨려 들어가면 징그러워 보였다.
        // 몸에 붙은 뒷다리는 따로 움직일 수 없어 가운데(55%)에서 잠든 몸으로 바꿔 함께 들어간다(사용자 결정, 2026-12-17).
        let shell = id.hasPrefix("turtle-") && (kind == .lie || kind == .rise)
        morphDuration = switch kind {
        case .stand: 0.16
        case .sit: 0.2
        case .lie: shell ? 0.22 : 0.42
        case .rise: shell ? 0.26 : 0.32
        }
        morphAt = CACurrentMediaTime()
        // 놓아 내려앉을 때(drop)는 바닥에 닿아 눌리는 것(touchdown)이 이미 있으므로 더 누르지 않는다.
        // 날다 내려앉은 새도 같다.
        plop = drop == nil && morphAt - landedAt > 0.5 ? (morphAt, kind) : nil
        // bounce 좌표를 새 몸(body) 좌표로 옮긴다. 막 만든 새 몸은 가운데 맞춤(x)만 옮겨져 있다.
        let shift = SIMD3<Float>(-Float(body.position.x), 0, 0)
        func local(_ m: simd_float4x4) -> MorphPose {
            var pose = MorphPose(m)
            pose.t += shift
            return pose
        }
        func box(_ node: SCNNode) -> (lo: SIMD3<Float>, hi: SIMD3<Float>)? {
            guard let (lo, hi) = node.geometry?.boundingBox, lo.x <= hi.x else { return nil }
            return (SIMD3<Float>(lo), SIMD3<Float>(hi))
        }
        // 몸통 안쪽 상자(부위 좌표). 블록으로 측정할 수 없으면 몸통 상자의 가운데 30%로 둔다.
        func core(of model: VoxelModel?, part: SCNNode) -> (lo: SIMD3<Float>, hi: SIMD3<Float>)? {
            if let model, let core = Self.shape(of: model).core { return core }
            guard let (lo, hi) = box(part) else { return nil }
            let mid = (lo + hi) / 2, half = (hi - lo) * 0.15
            return (mid - half, mid + half)
        }
        let newBody = parts["body"], oldBody = source.nodes["body"]
        let newCore = newBody.flatMap { core(of: model, part: $0) }
        let oldCore = oldBody.flatMap { core(of: Self.model(source.key), part: $0) }
        let newBodyPivot = newBody.map { SIMD3<Float>($0.simdPosition) } ?? .zero
        // 거북의 등딱지 꼭대기가 앞 몸보다 새 몸에서 내려간 높이(부위 좌표). 잠들면 다리를 넣고 등딱지가 바닥으로 내려가고(양수), 깨면 다시 올라온다(음수).
        // 전에는 몸의 축만 이어서, 앞 몸에서 새 몸으로 바꿔 보이는 프레임에 등딱지가 통째로 1에서 2칸(어른 9pt) 튀었다(EOLLA-358).
        let sink: Float = shell ? (oldBody.flatMap(box)?.hi.y ?? 0) - (newBody.flatMap(box)?.hi.y ?? 0) : 0
        // 접어 넣는 곳은 새 몸통 안쪽 상자를 조금 줄인 곳, 펴져 나오는 곳은 앞 몸통 안쪽 상자를 그때 보이던 자리로 옮긴 곳이다.
        let foldBox = newCore.map { (lo: $0.lo + newBodyPivot + 0.4, hi: $0.hi + newBodyPivot - 0.4) }
        let unfoldBox: (lo: SIMD3<Float>, hi: SIMD3<Float>)? = {
            guard let core = oldCore, let seen = source.seen["body"] else { return nil }
            let m = local(seen).matrix
            var lo = SIMD3<Float>(repeating: .infinity), hi = SIMD3<Float>(repeating: -.infinity)
            for i in 0..<8 {
                let corner = SIMD3<Float>(i & 1 == 0 ? core.lo.x : core.hi.x, i & 2 == 0 ? core.lo.y : core.hi.y, i & 4 == 0 ? core.lo.z : core.hi.z)
                let p = m * SIMD4(corner.x, corner.y, corner.z, 1)
                lo = simd_min(lo, SIMD3(p.x, p.y, p.z))
                hi = simd_max(hi, SIMD3(p.x, p.y, p.z))
            }
            return (lo + 0.4, hi - 0.4)
        }()
        func inside(_ p: SIMD3<Float>, _ box: (lo: SIMD3<Float>, hi: SIMD3<Float>)?) -> SIMD3<Float> {
            guard let box else { return p }
            return simd_clamp(p, simd_min(box.lo, box.hi), simd_max(box.lo, box.hi))
        }
        // 앞 부위를 새 몸에 옮겨 단다. 걸려 있던 동작과 치장은 뗀다. 치장은 새 부위에 새로 입혔다(dressHead).
        // 걷던 몸통의 치장을 그대로 두면 앉은 몸통의 치장과 둘로 겹쳤다(EOLLA-300).
        // 앞 머리를 새 머리와 번갈아 보일 때(keepOutfit)는 치장을 그대로 둔다. 둘이 한꺼번에 보이지 않으므로 겹치지 않는다.
        func adopt(_ node: SCNNode, keepOutfit: Bool = false) {
            node.removeAllActions()
            node.removeAllAnimations()
            // 먼저 장면에 붙이고 나서 치장을 뗀다. 장면 밖 노드는 바로 바뀌어 앞서 넘긴 변경과 순서가 어긋난다(detach).
            body.addChildNode(node)
            if !keepOutfit { for child in node.childNodes where child.name == "outfit" { child.removeFromParentNode() } }
        }
        let hidden: Float = 0.9
        let bodyDelay: Float = dog && !standing ? 0.1 : 0
        let tailDelay: Float = standing ? 0.08 : 0.14
        var tracks: [MorphTrack] = []
        var used = Set<String>()
        for name in Self.morphParts {
            guard let node = parts[name], !node.isHidden, let newBox = box(node) else { continue }
            let pivot = SIMD3<Float>(node.simdPosition)
            let rest = MorphPose(t: pivot)
            let match = source.seen[name] != nil ? name : Self.morphPartner[name].flatMap { source.seen[$0] != nil ? $0 : nil }
            let joint = SCNNode()
            body.addChildNode(joint)
            joint.addChildNode(node)
            guard let match, let old = source.nodes[match], let seen = source.seen[match], let oldBox = box(old) else {
                if shell {
                    // 거북이 깰 때 팔과 꼬리는 제 구멍 안쪽에서 밀려 나온다.
                    tracks.append(MorphTrack(node: joint, pivot: pivot, from: MorphPose(t: SIMD3(pivot.x * 0.4, pivot.y, pivot.z * 0.4), s: SIMD3(repeating: 0.8)), to: rest, delay: name == "head" ? 0.1 : 0))
                    continue
                }
                // 짝이 없는 새 부위는 앞 몸통 안에서 작게 시작해 펴져 나온다.
                tracks.append(MorphTrack(node: joint, pivot: pivot, from: MorphPose(t: inside(pivot, unfoldBox), s: SIMD3(repeating: 0.1)), to: rest, delay: 0))
                continue
            }
            used.insert(match)
            let from = local(seen)
            if shell {
                // 등딱지 안쪽(몸 가운데 쪽)으로 당긴 자리. 부위 뿌리를 가운데로 60% 옮기고 조금 줄이면 등딱지에 가려 구멍으로 들어가 보인다.
                func tucked(_ p: SIMD3<Float>) -> SIMD3<Float> { SIMD3(p.x * 0.4, p.y, p.z * 0.4) }
                // 머리는 등딱지가 오르내리는 만큼 같이 옮겨 목 구멍에 맞춘다. 다리는 그대로 둔다. 같이 내리면 발이 바닥 아래로 나왔다.
                let neckDrop = SIMD3<Float>(0, abs(sink), 0)
                switch name {
                case "body":
                    // 몸은 줄이지 않고 자리만 옮긴다. 두 몸의 등딱지 꼭대기를 같은 높이로 옮겨 어느 프레임에 바꿔 보여도 등딱지가 그대로 이어진다.
                    // 잠들 때는 가운데(55%)까지 앞 몸이, 깰 때는 60%까지 잠든 몸이 보인다. 앉은 몸에는 뒷다리가 붙어 있어,
                    // 등딱지가 낮을 때 보이면 발이 바닥 아래로 9pt까지 내려간다. 잠들 때는 앞 몸이 보이는 동안 덜 내려가게 조금 늦게 내린다.
                    let lying = kind == .lie, late: Float = lying ? 0.3 : 0
                    var new = MorphTrack(node: joint, pivot: pivot, from: MorphPose(t: from.t + SIMD3(0, sink, 0), r: from.r, s: from.s), to: rest, delay: late)
                    new.shown = lying ? (0.55, 2) : (0.6, 2)
                    tracks.append(new)
                    adopt(old)
                    var gone = MorphTrack(node: old, pivot: nil, from: from, to: MorphPose(t: pivot - SIMD3(0, sink, 0), r: from.r, s: from.s), delay: late)
                    gone.shown = lying ? (0, 0.55) : (0, 0.6)
                    tracks.append(gone)
                case "head" where kind == .lie:
                    // 잠든 머리는 등딱지 속 한 칸이라 그대로 숨겨 두고, 앞 머리를 목 구멍으로 넣는다.
                    var new = MorphTrack(node: joint, pivot: pivot, from: rest, to: rest, delay: 0)
                    new.shown = (1, 2)
                    tracks.append(new)
                    adopt(old)
                    // 아기는 머리가 등딱지만 해서 끝까지 얼굴이 보이다 툭 사라졌다. 더 작게 줄이고 거의 다 들어간 뒤(85%)에 감춘다.
                    var tuck = MorphTrack(node: old, pivot: nil, from: from, to: MorphPose(t: tucked(from.t) - neckDrop, r: from.r, s: from.s * 0.35), delay: 0)
                    tuck.shown = (0, 0.85)
                    tracks.append(tuck)
                case "head":
                    // 깰 때는 숨은 머리 칸을 바로 감추고 새 머리를 목 구멍 안쪽에서 내민다.
                    tracks.append(MorphTrack(node: joint, pivot: pivot, from: MorphPose(t: tucked(pivot) - neckDrop, s: SIMD3(repeating: 0.35)), to: rest, delay: 0.1))
                    adopt(old)
                    var gone = MorphTrack(node: old, pivot: nil, from: from, to: from, delay: 0)
                    gone.shown = (2, 3)
                    tracks.append(gone)
                default:
                    tracks.append(MorphTrack(node: joint, pivot: pivot, from: MorphPose(t: tucked(pivot), s: SIMD3(repeating: 0.8)), to: rest, delay: 0))
                    adopt(old)
                    var gone = MorphTrack(node: old, pivot: nil, from: from, to: from, delay: 0)
                    gone.shown = (2, 3)
                    tracks.append(gone)
                }
                continue
            }
            switch name {
            case "body":
                tracks.append(MorphTrack(node: joint, pivot: pivot, from: from.fitted(Self.fit(newBox, into: oldCore ?? oldBox, margin: hidden)), to: rest, delay: bodyDelay))
                adopt(old)
                tracks.append(MorphTrack(node: old, pivot: nil, from: from, to: rest.fitted(Self.fit(oldBox, into: newCore ?? newBox, margin: hidden)), delay: bodyDelay))
            case "tail":
                let oldCenter = from.r.act(from.s * (oldBox.lo + oldBox.hi) / 2), newCenter = (newBox.lo + newBox.hi) / 2
                // 둘 다 몸 가운데 줄에 있는 꼬리(등에 말아 올린 꼬리, 짧은 꼬리)는 돌리지 않고 크기만 바꾼다.
                // 돌리면 뒤로 뻗은 꼬리와 등에 말린 꼬리 사이를 반 바퀴 휘돌았다(차우차우, 포메라니안, 비숑).
                let turned = Self.centered(oldCenter) && Self.centered(newCenter) ? 0 : Self.sideYaw(oldCenter) - Self.sideYaw(newCenter)
                let sweep = atan2(sin(turned), cos(turned))
                tracks.append(MorphTrack(node: joint, pivot: pivot, from: MorphPose(t: from.t), to: rest, delay: tailDelay, sweep: sweep, back: Float(tuckSpan)))
                adopt(old)
                tracks.append(MorphTrack(node: old, pivot: nil, from: from, to: MorphPose(t: pivot, r: from.r, s: from.s), delay: tailDelay, sweep: sweep, back: Self.tuckAngle(oldCenter)))
            default:
                // 머리와 앞발은 새 부위를 앞 부위 상자에 맞춘 모습에서 시작한다.
                var track = MorphTrack(node: joint, pivot: pivot, from: from.fitted(Self.fit(newBox, into: oldBox)), to: rest, delay: 0)
                if name == "head", kind == .lie || kind == .rise {
                    // 잠든 머리는 앉은 머리와 모양이 달라 첫 프레임에 새 머리로 바꾸면 얼굴이 한 번에 툭 바뀌었다(차우차우, 페르시안, 랙돌, 바다거북, EOLLA-304 측정).
                    // 앞 머리를 새 머리 자리와 상자로 옮기며 앞쪽 절반 동안 보이고, 새 머리는 가장 빠르게 움직이는 가운데부터 보인다.
                    // 가운데서는 두 머리가 같은 상자에 있어 모양 차이만 움직임 속에 지나간다.
                    track.shown = (0.5, 2)
                    adopt(old, keepOutfit: true)
                    var stand = MorphTrack(node: old, pivot: nil, from: from, to: rest.fitted(Self.fit(oldBox, into: newBox)), delay: 0)
                    stand.shown = (0, 0.5)
                    stand.part = name
                    tracks.append(stand)
                }
                tracks.append(track)
            }
        }
        var leftovers = source.extras
        for name in Self.morphParts where !used.contains(name) {
            if let node = source.nodes[name], let seen = source.seen[name] { leftovers.append((node, seen)) }
        }
        for (node, seen) in leftovers {
            let from = local(seen)
            adopt(node)
            if shell {
                // 거북이 잠들 때 팔다리와 꼬리는 제 구멍으로 들어간다.
                tracks.append(MorphTrack(node: node, pivot: nil, from: from, to: MorphPose(t: SIMD3(from.t.x * 0.4, from.t.y, from.t.z * 0.4), r: from.r, s: from.s * 0.8), delay: 0))
                continue
            }
            tracks.append(MorphTrack(node: node, pivot: nil, from: from, to: MorphPose(t: inside(from.t, foldBox), r: from.r, s: from.s * 0.1), delay: 0))
        }
        morphTracks = tracks
        stepMorph(morphAt)
        boost(Double(morphDuration) + 0.3)
    }

    private func stepMorph(_ now: CFTimeInterval) {
        guard !morphTracks.isEmpty else { return }
        let progress = morphDuration > 0 ? Float(now - morphAt) / morphDuration : 1
        guard progress < 1 else { finishMorph(); return }
        let amount = Float(tuck), tucked = amount * Float(tuckSpan)
        for track in morphTracks {
            let u = max(0, min(1, (progress - track.delay) / (1 - track.delay)))
            let w = u * u * (3 - 2 * u)
            let pose: MorphPose
            if let sweep = track.sweep {
                let old = track.pivot == nil
                // 꼬리가 처음 방향에서 돈 각도. 새 꼬리는 앞 꼬리 방향에서 제 방향으로 돌아오고, 앞 꼬리는 새 꼬리 방향으로 돈다.
                let own = old ? -sweep * w : sweep * (1 - w)
                // 돌아서느라 꼬리를 넘기는 중(tuck)이면 그만큼 몸 바로 뒤로 가는 각도(back)로 당긴다. 다 넘기면 두 꼬리 모두 몸 바로 뒤에 있어
                // 거울상을 바꿔도 튀지 않는다. 새 꼬리에 넘긴 각도는 tuckTail이 더하므로 관절에서는 뺀다.
                let angle = own + (track.back - own) * amount
                // 새 꼬리는 앞쪽 절반에서 자라고 앞 꼬리는 뒤쪽 절반에서 줄어든다. 가운데서 둘이 겹쳐 꼬리 하나처럼 이어진다.
                let size = old ? 1 - Self.smooth(0.4, 0.92, u) : Self.smooth(0.08, 0.6, u)
                pose = MorphPose(t: simd_mix(track.from.t, track.to.t, SIMD3(repeating: w)),
                                 r: simd_quatf(angle: old ? angle : angle - tucked, axis: SIMD3(0, 1, 0)) * track.from.r,
                                 s: track.from.s * max(0.02, size))
            } else {
                pose = .mix(track.from, track.to, w)
            }
            var matrix = pose.matrix
            if let pivot = track.pivot { matrix.columns.3 = matrix * SIMD4(-pivot.x, -pivot.y, -pivot.z, 1) }
            // 새 머리 대신 보이는 앞 머리는 새 머리에 프레임 구동이 준 각도(졸기, 쓰다듬기)를 같이 받는다. 바꿔 보일 때 기울기가 튀지 않는다.
            if let part = track.part, let live = parts[part] { matrix = matrix * simd_float4x4(live.simdOrientation) }
            track.node.simdTransform = matrix
            if let shown = track.shown {
                let visible = progress >= shown.from && progress < shown.to
                if track.node.isHidden == visible { track.node.isHidden = !visible }
            }
        }
    }

    // 이어 주는 동안 몸을 돌리는 정도(0에서 1). 발을 짚은 뒤에 천천히 돌기 시작한다.
    private func morphTurnWeight(_ now: CFTimeInterval) -> CGFloat {
        guard !morphTracks.isEmpty, morphDuration > 0 else { return 1 }
        let x = min(1, max(0, (CGFloat(now - morphAt) / CGFloat(morphDuration) - 0.12) * 2))
        return x * x * (3 - 2 * x)
    }

    private func isMorphJoint(_ node: SCNNode) -> Bool {
        morphTracks.contains { $0.pivot != nil && $0.node === node }
    }

    // 부위 노드의 변환을 관절(이어 주기)을 뺀 채 root 좌표로 옮긴다. 이어 주기가 끝난 뒤의 자리다.
    private func settledTransform(of node: SCNNode, to root: SCNNode?) -> simd_float4x4 {
        var m = node.simdTransform
        var current = node.parent
        while let parent = current, parent !== body {
            if !isMorphJoint(parent) { m = parent.simdTransform * m }
            current = parent.parent
        }
        return body.simdConvertTransform(m, to: root)
    }

    // 부위 상자(src)를 상자(dst) 안에 맞추는 축 크기와 이동(부위 좌표). margin이 1보다 작으면 그만큼 안쪽으로 줄여 넣는다.
    private static func fit(_ src: (lo: SIMD3<Float>, hi: SIMD3<Float>), into dst: (lo: SIMD3<Float>, hi: SIMD3<Float>), margin: Float = 1) -> (t: SIMD3<Float>, s: SIMD3<Float>) {
        let size = simd_max(src.hi - src.lo, SIMD3(repeating: 0.01))
        let s = simd_clamp((dst.hi - dst.lo) * margin / size, SIMD3(repeating: 0.02), SIMD3(repeating: 4))
        return ((dst.lo + dst.hi) / 2 - s * (src.lo + src.hi) / 2, s)
    }

    // 위에서 볼 때 v가 뻗은 옆 방향 각도(앞 +z가 0, 오른쪽 +x가 π/2). 거의 위아래로만 뻗었으면 뒤로 본다.
    private static func sideYaw(_ v: SIMD3<Float>) -> Float {
        hypot(v.x, v.z) > 0.3 ? atan2(v.x, v.z) : .pi
    }

    // 꼬리 가운데(뿌리 기준)가 몸 가운데 줄에 있는지. 거울상을 바꿔도 거의 같은 자리라 넘기거나 돌릴 필요가 없다.
    private static func centered(_ v: SIMD3<Float>) -> Bool {
        abs(v.x) < 0.75
    }

    // 꼬리 가운데를 몸 바로 뒤(-z)로 보내는 옆 방향 회전. 뒤쪽으로 돌아간다.
    // 가운데 줄에 있는 꼬리는 돌리지 않는다. 등에 말아 올린 꼬리(비숑, 포메라니안)는 가운데가 앞쪽이라 전에는 반 바퀴 가까이 돌았다.
    // 전에는 2.4라디안까지만 돌려서, 발 앞까지 감은 러시안블루 꼬리가 몸 바로 뒤에 못 미친 채 거울상이 바뀌어 반대쪽으로 튀었다(EOLLA-383).
    private static func tuckAngle(_ center: SIMD3<Float>) -> Float {
        guard !centered(center) else { return 0 }
        let side = sideYaw(center)
        return side >= 0 ? .pi - side : -.pi - side
    }

    private static func smooth(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = max(0, min(1, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    // sitting이면 같은 펫의 자세끼리 이어 준다(beginMorph). captured는 부르는 쪽(먹이 연출)이 미리 잡아 둔 앞 자세로,
    // 이때는 먹이 자리를 측정한 뒤에 부르는 쪽이 이어 주기를 시작한다.
    private func rebuild(_ id: String, sitting: Bool = false, captured: MorphSource? = nil) {
        // 갈매기는 선 자세, 걷기, 잠의 부위가 모두 같다. 다시 세우지 않고 PetGull이 지금 자세에서 이어 옮긴다.
        if gull != nil, driving, !arriving, !switching, key != id, Self.baseID(key) == Self.baseID(id), let model = Self.model(id) {
            effects.clear(preservingWeather: true)
            shownThought = nil
            modelYaw = CGFloat(model.yaw)
            dressHead(id)
            recenterWeather()
            return
        }
        if sharesBody(id), let model = Self.model(id) {
            // 바라보는 각도만 바꾼다. 몸, 치장, 효과는 그대로 이어지고 자세의 차이는 carryPose가 녹인다.
            modelYaw = CGFloat(model.yaw)
            gait = 0
            stride = 0
            return
        }
        dropCarry()
        let source = captured ?? (sitting && canMorph(into: id) ? captureMorph() : nil)
        gull = nil
        morsel = nil
        finishMorph()
        if let source { detach(source) }
        let sit = source != nil
        fitted = nil
        // 멈춘 장면은 presentation이 갱신되지 않아 머리 자리가 마지막으로 그린 때의 값이다. 그 값으로 맞추면 높이가 틀어지므로(EOLLA-261) 이어 주지 않는다.
        let headBefore = !sit && driving && !scene.isPaused && !arriving && !switching && id != key ? headTarget() : nil
        effects.clear(preservingWeather: true)
        shownThought = nil
        // 장면이 멈춰 있으면(관리 창이 뒤에 있거나 가려짐) 오므라드는 동작이 진행되지 않아 앞 모델이 새 모델과 겹친 채 남는다(EOLLA-30). 그때는 바로 지운다.
        if (arriving || switching) && !scene.isPaused {
            // 열린 알 껍질(펫을 바꿀 때는 앞 펫)은 바로 지우지 않고 오므라들며 사라지게 둔다. 새 모델의 방향에 끌려 돌지 않도록 장면 기준으로 옮긴다.
            let shell = body
            let world = shell.worldTransform
            shell.removeFromParentNode()
            shell.transform = world
            shell.enumerateHierarchy { node, _ in
                // 빛은 받되 클릭 판정에서는 빠진다(떨어진 꼬리와 같다). 효과(effectMask)로 두면 조명을 받지 않아
                // 줄어드는 동안 윗면과 옆면이 한 색으로 납작해 보였다(EOLLA-335).
                node.categoryBitMask = PetEffects.foodMask
                // 앞 모델은 재질을 복사해 둔다. 같은 재질을 쓰면 새 펫의 털색으로 칠해진 채 줄어들었다.
                // 알 껍질도 같다. 복사하지 않으면 아기 색(알이 아닌 칠)으로 다시 칠해져 깨는 순간 껍질 색이 바뀌었다(EOLLA-335).
                if let geometry = node.geometry?.copy() as? SCNGeometry {
                    geometry.materials = geometry.materials.map { $0.copy() as? SCNMaterial ?? $0 }
                    node.geometry = geometry
                }
            }
            scene.rootNode.addChildNode(shell)
            // 반투명하게 겹치면 블록 안쪽 면이 비쳐 지저분하므로, 투명도 대신 빠르게 오므라들고 반짝임이 그 순간을 가린다.
            let shrink = SCNAction.scale(to: 0.01, duration: 0.16)
            shrink.timingMode = .easeIn
            shell.runThenRemove(shrink)
            leaving = leaving.filter { $0.parent != nil } + [shell]
        } else {
            body.removeFromParentNode()
        }
        body = SCNNode()
        bounce.addChildNode(body)
        parts.removeAll()
        tuckApplied = 0
        guard let model = Self.model(id) else { return }
        modelYaw = CGFloat(model.yaw)
        let shape = Self.shape(of: model)
        modelBack = shape.back
        modelFront = shape.front
        shadowHalf = shape.shadowHalf
        modelRump = shape.rump
        neck = shape.neck
        // 뒤집는 종족과 뒤집지 않는 종족(거북) 사이로 바뀌면 새 모델에 맞춰 바로 바꾼다.
        let mirrored = mirrors
        mirrors = Self.mirrors(id)
        if mirrored != mirrors { mirrorForYaw() }
        // 프레임 구동 중에는 방향을 바로 바꾸지 않고 천천히 돌아선다. 처음 그릴 때와 움직임 줄이기에서는 바로 맞춘다.
        if !driving || !hasYaw {
            yaw = restYaw(id)
            turn.eulerAngles.y = yaw
            mirrorForYaw()
            hasYaw = true
        } else if !arriving && !sit {
            // 자세 이어 주기(beginMorph)는 부위를 이어 붙여 옮기므로 눌림을 더하지 않는다. 먹고 앉을 때 이중으로 움직였다(EOLLA-287).
            poseAt = CACurrentMediaTime()
        }
        gait = 0
        stride = 0
        // 다른 펫이나 다음 단계로 바뀌면 앞 모델의 부위 도형을 버린다. 바탕화면 장면은 앱이 끝날 때까지 살아 있어서,
        // 버리지 않으면 자라거나 펫을 바꿀 때마다 본 모델의 도형과 그래픽 메모리가 쌓였다(출시 전 점검, 2026-11-17).
        let base = Self.baseID(id)
        if built.keys.contains(where: { !Self.samePet($0, base) }) { built = built.filter { Self.samePet($0.key, base) } }
        parts = assemble(model, on: body)
        basePositions = parts.mapValues(\.position)
        settleGull(model)
        buddyPlan = model.buddy
        moveBuddy(0)
        // 앉은 꼬리를 넘길 각도: 꼬리 가운데(피벗 기준)가 몸 바로 뒤(-z)에 오도록 돌린다. 몸 가운데 줄에 있는 꼬리는 돌리지 않는다.
        // 들려서 옆구리로 늘어뜨린 꼬리는 몸 가운데로 옮기며 곧게 세운다.
        tuckShift = shape.hang?.shift ?? 0
        if let hang = shape.hang {
            tuckSpan = hang.turn
        } else if let (lo, hi) = parts["tail"]?.geometry?.boundingBox {
            tuckSpan = CGFloat(Self.tuckAngle((SIMD3<Float>(lo) + SIMD3<Float>(hi)) / 2))
        } else {
            tuckSpan = 0
        }
        // 바탕화면과 작업실은 앉기, 걷기, 잠 모델을 미리 만들고 그래픽 메모리에도 올려 둔다.
        // 들거나 놓는 순간의 끊김을 줄인다. 관리 화면과 도감은 사용하지 않는 자세를 준비하지 않는다.
        // 모델은 백그라운드에서 풀고, 부위 도형은 한 프레임에 자세 하나씩 만든다. 전에는 세 자세를 한 번에 풀고 만들어
        // 펫이 바뀐 직후 메인 스레드가 10에서 17ms 멈췄다(앱 최적화 4차, EOLLA-42). 다음 단계 모델(upcoming)도 미리 풀어 자라는 순간을 가볍게 한다.
        // 백그라운드 풀기는 이 프레임의 일이 끝난 뒤 시작한다. 같이 돌면 메인 스레드의 모델 풀기가 3에서 5ms 느려졌다.
        if driving, !silhouette, !displayOnly {
            let poses = [base, base + "-walk", base + "-sleep", base + "-hold"]
            let next = upcoming.map { [$0, $0 + "-walk"] } ?? []
            DispatchQueue.main.async { [weak self] in
                Self.predecode(poses + next) {
                    self?.preparePoses(poses[...], base: base)
                    self?.prepareUpcoming()
                }
            }
        }
        finishRebuild(id)
        // key는 rebuild가 끝난 뒤에 바뀌므로 새 모델 이름으로 입힌다.
        dressHead(id)
        if let source, captured == nil { beginMorph(from: source, id: id) }
        if let before = headBefore { keepHead(at: before) }
    }

    // 새는 앉은 모델과 걷기 모델의 블록이 같고 바라보는 각도(yaw)만 다르다(scripts/models/species/bird.mjs). 앉고, 뛰고, 들릴 때 몸을 새로 만들지 않고 그대로 쓴다.
    // 새로 만들어 이어 주면(beginMorph) 같은 몸이 줄었다 커지며 날개 무늬가 사라졌다 나오고, 퍼덕이다 잡혔을 때는 기운 각도가 두 번 더해져 몸이 거꾸로 섰다.
    private func sharesBody(_ id: String) -> Bool {
        guard keyFlies, driving, !keyIsSleep, !switching, !arriving, key != id, Self.baseID(key) == Self.baseID(id) else { return false }
        return Self.twins(key, id)
    }
    private static var twinCache: [String: Bool] = [:]
    private static func twins(_ a: String, _ b: String) -> Bool {
        let name = a < b ? a + "/" + b : b + "/" + a
        if let known = twinCache[name] { return known }
        guard let one = model(a), let two = model(b) else { return false }
        let same = one.cells.count == two.cells.count && zip(one.cells, two.cells).allSatisfy { x, y in
            x.p == y.p && x.s == y.s && x.slot == y.slot && x.part == y.part && x.r == y.r
        } && one.pivots.allSatisfy { two.pivots[$0.key] == nil || two.pivots[$0.key] == $0.value }
        twinCache[name] = same
        return same
    }

    // 자세 모델의 부위 도형을 한 프레임에 하나씩 만들어 그래픽 메모리에 올린다. 그 사이 다른 펫으로 바뀌면 멈춘다.
    private func preparePoses(_ ids: ArraySlice<String>, base: String) {
        // 갈매기는 자세를 바꿔도 모델을 다시 세우지 않으므로 부위 도형을 미리 만들지 않는다.
        guard gull == nil, let id = ids.first, Self.baseID(key) == base else { return }
        if built[id] == nil, let model = Self.model(id) {
            let fresh = Array(templates(for: model).values)
            _ = Self.shape(of: model)
            if !fresh.isEmpty { view?.prepare(fresh, completionHandler: nil) }
        }
        DispatchQueue.main.async { [weak self] in self?.preparePoses(ids.dropFirst(), base: base) }
    }

    // 다음 단계 모델의 카메라 배율은 같은 단계의 치즈 고양이와 견줘 정한다(viewScale). 그 모델도 미리 풀고 배율을 계산해 둔다.
    private func prepareUpcoming() {
        guard let upcoming, let stage = Self.model(upcoming)?.stage, upcoming.hasPrefix("cat-") || upcoming.hasPrefix("dog-") else { return }
        let reference = "cat-\(stage)-cheese"
        Self.predecode([reference, reference + "-walk"]) { _ = Self.viewScale(upcoming) }
    }

    // 모델의 부위별 블록을 합친 노드. 같은 부위의 블록을 합쳐 렌더링 호출을 줄이고 관절 축은 보존한다.
    // 한 번 만든 모델은 기억해 두고 복제해 쓴다(자세가 바뀔 때마다 블록 수천 개를 다시 쌓으면 프레임이 끊긴다).
    private var built: [String: [String: SCNNode]] = [:]
    // 같은 펫의 자세 모델인지(앉기, 걷기, 잠).
    private static func samePet(_ id: String, _ base: String) -> Bool { baseID(id) == base }
    // 자세 모델 이름에서 앉은 모델 이름을 얻는다.
    static func baseID(_ id: String) -> String {
        for suffix in ["-walk", "-sleep", "-hold"] where id.hasSuffix(suffix) { return String(id.dropLast(suffix.count)) }
        return id
    }
    private func templates(for model: VoxelModel) -> [String: SCNNode] {
        if let ready = built[model.id] { return ready }
        // 꼭짓점 데이터는 모든 장면이 같이 쓰고(Self.meshes), 장면마다 제 재질만 끼운다.
        let result = Self.meshes(for: model).mapValues { mesh -> SCNNode in
            let geometry = SCNGeometry(sources: mesh.sources, elements: mesh.elements)
            geometry.materials = mesh.slots.map { materials[$0]! }
            return SCNNode(geometry: geometry)
        }
        built[model.id] = result
        return result
    }

    // 부위 하나의 블록을 합친 도형. 색 역할(재질)마다 면 묶음 하나다.
    private struct PartMesh {
        let sources: [SCNGeometrySource]
        let elements: [SCNGeometryElement]
        let slots: [String]
    }

    // 모델마다 블록 천여 개를 합치는 일은 앱 전체에서 한 번만 한다. 전에는 장면마다 SCNBox를 쌓아 flattenedClone으로 합쳤는데,
    // 도감처럼 장면이 여럿인 화면을 열 때마다 칸 수만큼 되풀이했고(칸마다 약 10ms), 실제 합치기는 첫 그리기 때 일어나 그동안 화면이 멈췄다(2026-11-14 측정).
    // 지금은 꼭짓점을 직접 계산해 한 번 만들고 모든 장면이 나눠 쓴다.
    private static var meshCache: [String: [String: PartMesh]] = [:]
    private static func meshes(for model: VoxelModel) -> [String: PartMesh] {
        if let ready = meshCache[model.id] { return ready }
        var result: [String: PartMesh] = [:]
        // 블록의 위치와 회전은 SceneKit 노드와 같은 규칙으로 계산해야 하므로 빈 노드에 넣어 변환 행렬을 읽는다.
        let probe = SCNNode()
        for (part, cells) in Dictionary(grouping: model.cells, by: \.part) {
            let pivot = model.pivots[part] ?? [0, 0, 0]
            var vertices: [SCNVector3] = [], normals: [SCNVector3] = []
            var indices: [String: [UInt32]] = [:]
            var slots: [String] = []
            vertices.reserveCapacity(cells.count * 24)
            normals.reserveCapacity(cells.count * 24)
            for cell in cells {
                // 재질마다 블록을 아주 조금씩 다르게 키운다. 다른 색 블록의 면이 같은 자리에 겹치면(걷기 자세의 다리와 배, 머리 무늬 등)
                // 어느 면을 그릴지 프레임마다 달라져 크게 볼 때 반짝거렸다. 크기 차이는 화면에서 1픽셀이 안 된다.
                let grow = Float(PetTint.slots.firstIndex(of: cell.slot) ?? 0) * 0.004
                let half = simd_float3(cell.s[0] + grow, cell.s[1] + grow, cell.s[2] + grow) / 2
                probe.simdPosition = simd_float3(cell.p[0] - pivot[0], cell.p[1] - pivot[1], cell.p[2] - pivot[2])
                probe.simdEulerAngles = cell.r.map { simd_float3($0[0], $0[1], $0[2]) } ?? .zero
                let transform = probe.simdTransform
                if indices[cell.slot] == nil { slots.append(cell.slot) }
                // 면 여섯 개. 꼭짓점은 바깥에서 볼 때 시계 반대 방향으로 돈다.
                for axis in 0..<3 {
                    let u = (axis + 1) % 3, v = (axis + 2) % 3
                    for sign in [Float(1), -1] {
                        var normal = simd_float4(repeating: 0)
                        normal[axis] = sign
                        let turned = transform * normal
                        let base = UInt32(vertices.count)
                        let ring: [(Float, Float)] = sign > 0 ? [(-1, -1), (1, -1), (1, 1), (-1, 1)] : [(-1, 1), (1, 1), (1, -1), (-1, -1)]
                        for (a, b) in ring {
                            var corner = simd_float4(0, 0, 0, 1)
                            corner[axis] = sign * half[axis]
                            corner[u] = a * half[u]
                            corner[v] = b * half[v]
                            let point = transform * corner
                            vertices.append(SCNVector3(point.x, point.y, point.z))
                            normals.append(SCNVector3(turned.x, turned.y, turned.z))
                        }
                        indices[cell.slot, default: []] += [base, base + 1, base + 2, base, base + 2, base + 3]
                    }
                }
            }
            result[part] = PartMesh(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
                                    elements: slots.map { SCNGeometryElement(indices: indices[$0]!, primitiveType: .triangles) },
                                    slots: slots)
        }
        meshCache[model.id] = result
        return result
    }

    private static let headDecorations: Set<String> = ["frill", "dewlap", "beard", "eyesClosed", "eyesDroop", "cheek", "tongue", "jaw"]

    private func assemble(_ model: VoxelModel, on body: SCNNode) -> [String: SCNNode] {
        var parts: [String: SCNNode] = [:]
        for (part, template) in templates(for: model) {
            let pivot = model.pivots[part] ?? [0, 0, 0]
            let merged = template.clone()
            merged.name = part
            merged.position = SCNVector3(pivot[0], pivot[1], pivot[2])
            parts[part] = merged
        }
        // 장식 부위는 머리를 부모로 삼아 고개를 움직일 때 함께 따라간다. 처음부터 머리에 붙인다.
        // 전에는 몸에 붙였다가 떼어 머리로 옮겼는데, 화면이 깨어난 뒤 장면이 굳은 동안 이 옮기기가 SceneKit 오류
        // "child is already inserted in a tree"를 냈다(EOLLA-331, 2026-12-14 실기 로그의 호출 기록: updateNSView, frame의 SCNTransaction.commit, 한 번에 장식 수만큼).
        // 같은 오류 뒤에 장면 트리가 어긋나 앱이 죽은 일이 있어(EOLLA-325) 한 묶음 안에서 같은 노드를 붙였다 떼었다 다시 붙이지 않는다.
        let head = parts["head"]
        for (name, node) in parts {
            if let head, Self.headDecorations.contains(name) {
                node.position = SCNVector3(node.position.x - head.position.x, node.position.y - head.position.y, node.position.z - head.position.z)
                head.addChildNode(node)
            } else if name.hasPrefix("tip"), let wing = parts["wing" + name.dropFirst(3)] {
                // 새의 날개 끝은 손목에서 꺾인다. 팔에 해당하는 날개를 부모로 삼는다.
                node.position = SCNVector3(node.position.x - wing.position.x, node.position.y - wing.position.y, node.position.z - wing.position.z)
                wing.addChildNode(node)
            } else {
                body.addChildNode(node)
            }
        }
        for name in ["crack", "crack2", "peek", "eyesClosed", "eyesDroop", "tongue"] + Self.wingParts { parts[name]?.isHidden = true }
        // 가운데는 꼬리를 빼고 잡는다. 꼬리가 옆으로 긴 앉은 모델(고양이)을 꼬리까지 넣어 맞추면 몸이 한쪽으로 3칸쯤 밀려,
        // 몸을 반대로 돌려 거울상이 바뀌는 순간 그 두 배만큼 옆으로 툭 튀었다(2026-11-16).
        var low = CGFloat.infinity, high = -CGFloat.infinity
        for (name, node) in parts where name != "tail" {
            let (lo, hi) = node.boundingBox
            guard lo.x <= hi.x else { continue }
            low = min(low, node.position.x + lo.x)
            high = max(high, node.position.x + hi.x)
        }
        if low > high { let bounds = body.boundingBox; low = bounds.min.x; high = bounds.max.x }
        body.position.x = -(low + high) / 2
        return parts
    }

    private func finishRebuild(_ id: String) {
        // 떨어진 꼬리는 새 모델에서도 바로 숨긴다. 다음 프레임까지 기다리면 꼬리가 잠깐 나타났다 사라진다.
        applyTail(CACurrentMediaTime())
        frame(scale: Self.viewScale(id), height: Self.viewHeight(id), animated: arriving || growing)
        // 자세(앉기, 걷기, 잠)가 바뀌면 몸 가운데도 바뀌므로 비와 눈을 다시 맞춘다.
        recenterWeather()
    }

    // MARK: 쉬는 몸 (EOLLA-304)
    // 앉은 몸의 자세(sitPose)와 숨쉬기 노드(stepRest)는 프레임마다 지금 상태에서 목표로 옮긴다.
    // 기분 동작(animate)은 목표와 시작 시각만 정하고 자세를 직접 넣지 않는다. 그래서 기분이 바뀌거나 쓰다듬기가 시작하고 끝나도,
    // 하던 버릇, 기지개, 하품, 숨쉬기가 한 프레임에 끊기거나 처음부터 다시 시작하지 않는다.

    // 0에서 1로 부드럽게 오르는 곡선. 0과 1 밖은 잘라 낸다.
    private static func smoothstep(_ x: CGFloat) -> CGFloat {
        let u = min(1, max(0, x))
        return u * u * (3 - 2 * u)
    }

    // 오르고(rise) 머물고(hold) 내리는(fall) 세기(0에서 1). 시작 전과 끝난 뒤는 0이다.
    private static func envelope(_ x: CGFloat, rise: CGFloat, hold: CGFloat, fall: CGFloat) -> CGFloat {
        guard x > 0, x < rise + hold + fall else { return 0 }
        if x < rise { return smoothstep(x / rise) }
        if x < rise + hold { return 1 }
        return 1 - smoothstep((x - rise - hold) / fall)
    }

    // 0에서 부풀었다 0으로 돌아오는 한 박(length초). 쪼기, 까딱이기처럼 짧게 치는 움직임에 쓴다.
    private static func pulse(_ x: CGFloat, _ length: CGFloat) -> CGFloat {
        guard x > 0, x < length else { return 0 }
        let s = sin(x / length * .pi)
        return s * s
    }

    // 목표로 시간 상수(tau, 초)만큼 다가간다. 초당 그리는 장 수와 상관없이 같은 빠르기다.
    private static func approach(_ value: CGFloat, _ goal: CGFloat, dt: CGFloat, tau: CGFloat) -> CGFloat {
        value + (goal - value) * (1 - exp(-dt / tau))
    }

    private static func approach(_ value: SCNVector3, _ goal: SCNVector3, rate: (x: CGFloat, y: CGFloat, z: CGFloat), dt: CGFloat) -> SCNVector3 {
        SCNVector3(value.x + (goal.x - value.x) * min(1, dt * rate.x),
                   value.y + (goal.y - value.y) * min(1, dt * rate.y),
                   value.z + (goal.z - value.z) * min(1, dt * rate.z))
    }

    // a에서 b로 w(0에서 1)만큼 섞는다.
    private static func mix(_ a: SCNVector3, _ b: SCNVector3, _ w: CGFloat) -> SCNVector3 {
        SCNVector3(a.x + (b.x - a.x) * w, a.y + (b.y - a.y) * w, a.z + (b.z - a.z) * w)
    }

    private static func mix(_ a: WorkAngles, _ b: WorkAngles, _ w: CGFloat) -> WorkAngles {
        (mix(a.head, b.head, w), mix(a.armL, b.armL, w), mix(a.armR, b.armR, w), a.lift + (b.lift - a.lift) * w)
    }

    private static func orient(_ node: SCNNode, to angles: SCNVector3) {
        if !SCNVector3EqualToVector3(node.eulerAngles, angles) { node.eulerAngles = angles }
    }
    // 새의 머리 높이(머리 관절이 바닥에서 1.8칸보다 높은 만큼, 어른 참새가 1). 쪼아 먹거나 자판을 쫄 때 숙이는 정도에 곱한다. 키가 큰 올빼미는 5.5칸보다 높은 만큼이고 어른이 1이다.
    // 머리가 낮은 아기가 어른만큼 숙이면 부리가 바닥에 박히고 얼굴이 맥북 뚜껑에 가렸다.
    private var headHeight: CGFloat {
        let y = CGFloat(basePositions["head"]?.y ?? 0)
        return min(1, max(0, keyToddles ? (y - 5.5) / 6.5 : (y - 1.8) / 4.2))
    }
    // 졸 때 고개를 떨구는 각도. 독수리는 조금만 숙인다. 깊이 숙이면 감은 눈이 눈썹뼈에 가려 보이지 않는다.
    private var dozeBow: CGFloat { keyStruts ? 0.08 : 0.22 }
    // 새가 몸을 앞으로 숙일 때(angle) 엉덩이 관절(다리 피벗)이 제자리에 있도록 몸을 옮기는 거리. 몸은 바닥 가운데를 축으로 돌므로 그대로 숙이면 발이 바닥을 파고들며 미끄러진다.
    // 다리를 같은 각도만큼 되돌리면 발은 바닥에 붙은 채 몸만 숙는다.
    private func hipShift(_ angle: CGFloat) -> (y: CGFloat, z: CGFloat) {
        guard let hip = basePositions["legBL"] else { return (0, 0) }
        return Self.pivotShift(angle, y: CGFloat(hip.y), z: CGFloat(hip.z))
    }
    private static func pivotShift(_ angle: CGFloat, y: CGFloat, z: CGFloat) -> (y: CGFloat, z: CGFloat) {
        guard angle != 0 else { return (0, 0) }
        return (y - y * cos(angle) + z * sin(angle), z - y * sin(angle) - z * cos(angle))
    }
    // 새가 먹이를 쪼는 동안 몸을 숙이는 각도와, 그 위에서 고개를 더 숙이는 각도. 머리가 높이 달린 어른일수록 깊이 숙여야 부리가 바닥에 닿는다.
    private var peckBow: CGFloat { 0.06 + 0.52 * headHeight }
    private var peckDip: CGFloat { 0.34 + 0.3 * headHeight }
    // 몸을 angle만큼 돌리고 쪼았을 때 부리 끝이 몸 가운데에서 옆으로 나오는 거리(칸). 음식을 놓을 때는 아직 쪼기 전이라 쪼는 각도로 계산한다(startMeal).
    private func peckReach(turned angle: CGFloat) -> CGFloat {
        guard let box = parts["head"]?.geometry?.boundingBox, let neck = basePositions["head"] else { return 0 }
        // 고개 피벗에서 본 부리 끝(singNote와 같은 자리)
        let y = box.min.y + (box.max.y - box.min.y) * 0.35, z = box.max.z
        let up = neck.y + y * cos(peckDip) - z * sin(peckDip), out = neck.z + y * sin(peckDip) + z * cos(peckDip)
        return (hipShift(peckBow).z + up * sin(peckBow) + out * cos(peckBow)) * sin(angle)
    }

    // MARK: 새의 날갯짓
    // 떠 있는 까닭은 넷이다: 들림, 옮겨 날기(trip), 반가워 제자리에서 퍼덕이기(flutter), 화면 쪽으로 날아오기(보물상자). 까닭이 없어졌는데 떠 있으면 스스로 내려앉는다.
    // 까닭마다 높이(raise)와 목표 몸가짐(PetFlight.Pose)만 정하고 지금 몸가짐(air)이 짧게 따라간다. 도중에 들거나 놓거나 다른 일이 생겨도 그 높이와 자세에서 이어 간다.
    // 날던 중에 다른 자세 모델로 바꿀 일(앉기, 잠, 먹이)이 생기면 내려앉아 날개를 접은 뒤에 바꾼다(update의 landingUpdate).

    // 들렸을 때 손끝에서 떠 있는 높이(칸). 몸이 작을수록 낮다.
    private var hoverHeight: CGFloat { 1 + 1.2 * headHeight }
    // 들린 새가 버둥거리는 정도. 처음 1초는 1이고 2.5초까지 차츰 느긋해진다. 세게 흔들면 다시 버둥거린다(heldAt).
    private func heldFuss(_ now: CFTimeInterval) -> CGFloat { max(0.35, min(1, 1 - CGFloat(now - heldAt - 1) / 1.5)) }

    private func stepAir(_ now: CFTimeInterval, dt: CGFloat, pull: CGFloat) {
        guard keyFlies, !keyIsSleep, mealID == nil || flutter != nil else {
            if aloft { foldWings() }
            return
        }
        let style = keyFlight
        let held = liveMood == .held, toward = running && heading != nil
        drift = Self.approach(drift, max(-1, min(1, pull / 700)), dt: dt, tau: 0.12)
        if held || toward || trip != nil { flutter = nil; encore = nil }
        if let own = flutter {
            let time = own.time + Double(dt)
            flutter = time < own.plan.length ? (own.plan, time) : nil
        }
        let path = held ? nil : trip ?? flutter
        var goal: PetFlight.Pose
        if !held { grip = nil }
        if held || toward || path != nil { descent = nil }
        // 콩콩 뛰던 새를 잡으면 뛰어오른 높이에서 이어 간다. 떠 있는 동안은 몸의 높이를 poseAir가 새로 정한다.
        if held, !aloft, gull == nil { raise = max(raise, CGFloat(body.position.y) - hipShift(CGFloat(body.eulerAngles.x)).y) }
        if held {
            // 처음에는 놀라 바쁘게 파닥이고 차츰 느긋해진다. 아기와 꼬마는 어른보다 바쁘다. 독수리는 처음부터 느리고 크게 젓는다(PetFlight.hover).
            // 날던 새를 잡으면 그 높이에 머문다. 낮추면 잡은 손끝에서 몸이 빠져나갔다.
            let fuss = heldFuss(now), height = grip ?? max(hoverHeight, airborne ? raise : 0)
            grip = height
            raise = Self.approach(raise, height + 0.25 * sin(CGFloat(now - heldAt) * 2.6), dt: dt, tau: 0.1)
            // 갈매기는 놀라 몇 번 크게 저은 뒤 날개를 편 채 바람을 탄다. 배를 따라 나는 갈매기처럼 끄는 쪽으로 미끄러지고, 3초마다 두어 번 더 젓는다.
            let rests = gull != nil && gull?.rig.stage != "baby" && fuss < 0.8 && (now - heldAt).truncatingRemainder(dividingBy: 3.2) > 0.7
            goal = rests ? PetFlight.descend(style) : PetFlight.hover(style)
            goal.reach *= 0.8 + 0.2 * fuss
            goal.rate *= (0.8 + 0.25 * fuss) * (1.3 - 0.3 * (gull.map { CGFloat($0.rig.size) } ?? headHeight))
        } else if let path {
            // 눈 오는 날 가볍게 뛰던 중에 날아오르게 되면 웅크리는 동안 부드럽게 내려온다.
            raise = Self.approach(raise, path.plan.altitude(at: path.time), dt: dt, tau: path.time < path.plan.lead ? 0.06 : 0.02)
            goal = path.plan.pose(at: path.time)
        } else if toward {
            raise = Self.approach(raise, 2 + 2.5 * headHeight, dt: dt, tau: 0.16)
            goal = PetFlight.toward(style)
        } else if raise > 0 {
            // 천천히 내려오기 시작해 천천히 닿는다. 높을수록 오래 걸린다. 막 발을 떼려던 참이면 몸을 세워 막지 않고 그대로 내려선다.
            // 갈매기는 편 날개로 바람을 안고 조금 더 천천히 내려온다.
            let fall = descent ?? (raise, 0), time = fall.time + Double(dt)
            descent = (fall.from, time)
            raise = fall.from * (1 + cos(min(1, CGFloat(time) / style.fall(from: fall.from)) * .pi)) / 2
            goal = !airborne ? PetFlight.Pose() : raise > 3 ? PetFlight.descend(style) : PetFlight.flare(style)
        } else {
            goal = PetFlight.landed(now - landedAt, style: style)
        }
        if raise > 0.6 { airborne = true }
        let coming = path.map { $0.time < $0.plan.touch } ?? (held || toward)
        if airborne, !coming, raise < 0.04 {
            raise = 0
            airborne = false
            landedAt = now
            touchdown = (now, gull == nil ? 0.1 : 0.05)
            // 바닥을 달리던 아기 갈매기는 계획대로 마저 달리다 멈춘다(PetFlight.skid).
            if gull == nil || path == nil { goal = PetFlight.landed(0, style: style) }
        }
        // 웅크리거나 날개를 치켜든 채 그만두었으면 그 자세를 다 거둔 뒤에 마친다. 바로 마치면 몸과 날개가 한 프레임에 접혔다.
        guard held || toward || path != nil || raise > 0 || now - landedAt < style.perch || aloft && !air.settled else {
            if aloft {
                foldWings()
                if let act = encore { encore = nil; perform(act) }
            }
            return
        }
        if !aloft {
            // 지금 자세에서 이어 간다.
            aloft = true
            air = gull == nil ? PetFlight.Pose(pitch: body.eulerAngles.x) : PetFlight.Pose()
            airHead = keyToddles ? takeHead() : parts["head"]?.eulerAngles ?? SCNVector3Zero
            airRoll = gull == nil ? body.eulerAngles.z : 0
            airKick = 0
            wingPhase = .pi / 2
        }
        air.follow(goal, dt: dt, style: style)
        // 첫 날갯짓은 늘 치켜든 날개를 내려치며 시작한다. 적게 그릴 때는 박자가 어긋나 떨려 보이지 않게 천천히 젓는다.
        // 그만 저을 때는 젓던 자리에서 잦아들고, 다 멎은 뒤에 박자를 되돌린다. 바로 되돌리면 날개를 편 채 내려앉는 독수리의 날개가 한 프레임에 9도쯤 툭 올라갔다.
        if goal.reach == 0, air.reach < 0.08 {
            if air.reach < 0.004 { wingPhase = .pi / 2 }
        } else {
            wingPhase += dt * 2 * .pi * min(air.rate, CGFloat(frameRate) / 4.5)
        }
        // 내려앉는 동안 쉬는 박자로 떨어지면 날갯짓이 뚝뚝 끊긴다.
        if boostUntil < now + 0.2 { boost(0.5) }
    }

    // 날개를 접고 떠 있던 자취(펼친 꼬리, 굽힌 다리)를 지운다. 뜨기 전에 뛰던 걸음도 처음부터 다시 센다.
    // 걷다가 잡힌 새를 놓으면 앉은 모델로 바뀌기 직전 한 프레임에 남은 걸음만큼 톡 튀었다.
    private func foldWings() {
        aloft = false
        airborne = false
        gait = 0
        stride = 0
        flutter = nil
        descent = nil
        grip = nil
        drift = 0
        air = PetFlight.Pose()
        airRoll = 0
        guard gull == nil else { return }
        habitSag = 0
        if keyToddles {
            // 날며 바라보던 고개에서 이어 앉거나 걷는다(takeHead).
            headRest = airHead
            gazeLead = airHead
        }
        // 옆으로 기울이느라 밀린 몸을 되돌린다. 새는 모든 모델의 가운데가 0이다. 다른 종족의 웅크려 자는 모델은 가운데를 맞추느라 옮겨 둔 값(assemble)이 있어 건드리지 않는다.
        if keyFlies { body.position.x = 0 }
        for name in ["tail", "legBL", "legBR"] { parts[name]?.scale = SCNVector3(1, 1, 1) }
        wings = Wings()
    }

    // 창이 따라오지 않는 장면(펫 작업실, 확인용 렌더링)에서는 제자리에서 날아올랐다 내려앉기를 되풀이한다.
    private func rehearseTrip(_ now: CFTimeInterval, dt: CGFloat) {
        guard keyFlies, running, heading == nil, mealID == nil, liveMood != .held else {
            trip = nil
            nextTrip = 0
            return
        }
        if let own = trip {
            let time = own.time + Double(dt)
            trip = time < own.plan.length ? (own.plan, time) : nil
            if trip == nil { nextTrip = now + 0.8 }
        } else if now >= nextTrip {
            let stage = Self.model(key)?.stage, reach = PetFlight.reach(stage, style: keyFlight)
            trip = (PetFlight.trip(stage, distance: (reach.lowerBound + reach.upperBound) / 2, style: keyFlight, ceiling: Self.ceiling(key, outfits: outfits)), 0)
        }
    }

    // 참새와 갈매기와 올빼미가 제자리에서 퍼덕이기 시작한다. 이미 떠 있으면 하던 것을 이어 간다.
    private func startFlutter(small: Bool = false) {
        guard keyFlies, !keyStruts, !keyIsSleep, driving, !aloft else { return }
        flutter = (PetFlight.flutter(Self.model(key)?.stage, small: small, style: keyFlight), 0)
        boost(0.5)
    }

    // 지금 몸가짐(air)을 부위에 넣는다. 발이 바닥에 있을 때는 엉덩이 관절을, 떠 있을 때는 몸 가운데를 축으로 숙이고 든다.
    // 날개를 내려치면 몸이 조금 솟고, 고개는 몸이 기운 만큼 되돌려 앞을 계속 본다. roll은 옆 기울기, kick은 다리를 버둥거리는 크기, look은 고개에 더할 각도다.
    // 올빼미는 큰 날개를 천천히 저어 몸이 더 크게 출렁인다. 다리가 짧아 굽힌 티가 나지 않으므로 웅크릴 때 몸도 조금 눌린다.
    private func poseAir(_ t: CGFloat, dt: CGFloat, roll: CGFloat = 0, kick: CGFloat = 0, look: SCNVector3 = SCNVector3Zero) {
        let leg = max(1, CGFloat(basePositions["legBL"]?.y ?? 2)), up = Self.smoothstep(raise / 1.5)
        let axis = CGFloat(basePositions["wingL"]?.y ?? 5) * 0.8
        let foot = hipShift(air.pitch), middle = Self.pivotShift(air.pitch, y: axis, z: 0)
        let dip = air.crouch * leg * 0.3 * (1 - up)
        let swing = sin(wingPhase), rising = cos(wingPhase)
        airRoll = Self.approach(airRoll, roll, dt: dt, tau: keyStruts ? 0.18 : keyToddles ? 0.14 : 0.06)
        airKick = Self.approach(airKick, kick, dt: dt, tau: 0.06)
        body.position.y = foot.y + (middle.y - foot.y) * up - dip - sin(wingPhase - 0.6) * air.reach * (0.2 + 0.2 * headHeight) * (keyStruts ? 1.8 : keyToddles ? 1.75 : 1) * up
        body.position.z = foot.z + (middle.z - foot.z) * up
        body.eulerAngles = SCNVector3(air.pitch, 0, airRoll)
        if keyStruts {
            // 크게 기울이므로 옆으로도 몸 가운데를 축으로 돈다.
            body.position.x = axis * cos(air.pitch) * sin(airRoll) * up
            body.position.y += axis * cos(air.pitch) * (1 - cos(airRoll)) * up
        }
        if keyToddles { habitSag = 0.11 * air.crouch * (1 - up) }
        for (name, side) in [("legBL", CGFloat(-1)), ("legBR", CGFloat(1))] {
            guard let node = parts[name] else { continue }
            // 버둥거리는 박자는 화면에 보이는 쪽을 따른다. 끌리며 거울상이 바뀔 때 두 다리가 서로 바뀌지 않는다.
            node.eulerAngles = SCNVector3(air.legs - air.pitch + airKick * sin(flail * (keyToddles ? 10 : 14) + side * mirrorSide), 0, side * 0.12 * up)
            node.scale = SCNVector3(1, (leg - dip) / leg, 1)
        }
        if let tail = parts["tail"] {
            tail.eulerAngles = SCNVector3(air.tail + swing * air.reach * 0.06, 0, 0)
            tail.scale = SCNVector3(1 + 0.8 * air.fan, 1, 1)
        }
        if let head = parts["head"] {
            // 갸웃하는 동작이 도는 동안은 그 각도를 따라 두었다가, 동작이 끝나거나 끊기면 거기서 이어 간다.
            if head.hasActions {
                airHead = head.eulerAngles
            } else if keyToddles {
                airHead = Self.approach(airHead, look, rate: (8, 8, 8), dt: dt)
                levelHead(airHead)
            } else {
                let rate: CGFloat = keyStruts ? 8 : 20
                airHead = Self.approach(airHead, SCNVector3(-air.pitch * 0.85 + look.x, look.y, look.z), rate: (rate, rate, rate), dt: dt)
                head.eulerAngles = airHead
            }
            // 젖힌 몸 위에서 고개만 앞으로 숙이면 턱이 가슴에 파묻혀 분홍 볼이 반쯤 가려졌다. 숙인 만큼 목을 빼 얼굴을 가슴 위로 올린다.
            // 빼는 길이는 목에서 턱까지의 길이(chin.z)에서 목이 이미 앞으로 나와 있는 만큼(neck.z)을 뺀 것이다(아기와 꼬마 2.5칸, 어른 1.5칸).
            // 목이 앞에 나온 어른은 턱이 가슴 밖으로 더 나가 있어 조금만 빼도 된다. 턱까지의 길이를 다 쓰면 어른의 볼 밑이 벌어져 목이 드러났다.
            // 독수리는 목 갈기가 턱 밑까지 덮어 목을 빼지 않아도 얼굴이 묻히지 않는다.
            if keyHops, let neck = basePositions["head"], let chin = basePositions["tongue"] {
                let out = Self.pivotShift(max(0, airHead.x), y: 0, z: CGFloat(chin.z - neck.z))
                neckGoal = CGPoint(x: out.z, y: out.y)
            }
        }
        // 날개 끝은 어깨보다 늦게 따라온다. 올릴 때는 끝이 처지고 조금 접히며, 내려칠 때는 활짝 펴져 위로 휜다.
        // 관리 창 무대는 폭이 날개를 활짝 편 만큼뿐이라 끝이 옆으로 잘린다. 뒤로 조금 접은 채 젓는다.
        let open = min(air.open, displayOnly && fitted != nil ? 0.8 : 1)
        // 앞으로 누운 몸을 되돌려 편 날개를 바닥과 나란히 둔다. 올빼미는 날개를 펴는 만큼만 되돌린다.
        let level = keyStruts ? -air.pitch : keyToddles ? -air.pitch * 0.9 * Self.smoothstep((open - 0.2) / 0.5) : 0
        for side in [-1, 1] as [CGFloat] {
            poseWing(side, open: open, flap: (air.flap + air.reach * swing) * min(1, open / 0.3), bend: (-0.15 - 0.4 * rising) * air.reach,
                     fold: 0.22 * max(0, rising) * air.reach, twist: air.twist + 0.25 * rising * air.reach, level: level)
        }
    }

    // 한쪽 날개의 자세. open은 편 정도(0에서 1), flap은 위로 드는 각도, bend는 손목 위아래, fold는 더 접는 정도, twist는 날개 앞을 드는 각도다.
    // level은 숙인 몸을 되돌리는 각도다. 독수리와 올빼미는 몸을 앞으로 눕혀 날므로 그만큼 되돌려야 편 날개가 바닥과 나란하다.
    private struct Wing {
        var open: CGFloat = 0, flap: CGFloat = 0, bend: CGFloat = 0, fold: CGFloat = 0, twist: CGFloat = 0, level: CGFloat = 0
        // 다른 날개를 w만큼 더한다. 두 자세의 차이를 잡고(w가 -1) 줄여 가며 얹는 데 쓴다.
        func adding(_ other: Wing, _ w: CGFloat) -> Wing {
            Wing(open: open + other.open * w, flap: flap + other.flap * w, bend: bend + other.bend * w, fold: fold + other.fold * w, twist: twist + other.twist * w, level: level + other.level * w)
        }
    }
    private struct Wings {
        var left = Wing(), right = Wing()
        func adding(_ other: Wings, _ w: CGFloat) -> Wings { Wings(left: left.adding(other.left, w), right: right.adding(other.right, w)) }
    }

    // 이번 프레임에 할 한쪽 날개(side가 1이면 오른쪽)의 자세를 정한다. 부위에는 프레임 끝에 넣는다(layWings).
    private func poseWing(_ side: CGFloat, open: CGFloat, flap: CGFloat = 0, bend: CGFloat = 0, fold: CGFloat = 0, twist: CGFloat = 0, level: CGFloat = 0) {
        let wing = Wing(open: open, flap: flap, bend: bend, fold: fold, twist: twist, level: level)
        if side < 0 { wings.left = wing } else { wings.right = wing }
    }

    // 조금만 펼 때(open 0.2까지)는 몸 옆에 붙은 접은 날개 판(arm)을 들고, 더 펴면 깃이 부채처럼 벌어진 편 날개(wing과 손목에서 꺾이는 tip)를 쓴다.
    // 접은 판을 그대로 옆으로 뻗으면 팔에 낀 막대처럼 보였다. 덜 폈을 때(back)는 팔이 옆구리를 따라 늘어지고 손은 뒤를 가리키며, 펼수록 팔이 옆으로 들리고 손이 바깥으로 벌어진다.
    // 둘을 한 프레임에 바꾸면 날개가 툭 바뀌어 보인다. 0.2에서 0.45 사이에서 접은 판은 옆구리로 들어가며 줄고, 편 날개는 그 안에서 자라 나온다.
    // 오일러 각으로는 펴면서 젓는 모양이 나오지 않아 회전을 겹쳐 쓴다.
    private func layWings(_ pose: Wings) {
        guard keyFlies, !keyIsSleep else { return }
        for (side, wing) in [(CGFloat(-1), pose.left), (1, pose.right)] { layWing(side, wing) }
    }

    private func layWing(_ side: CGFloat, _ pose: Wing) {
        let name = side < 0 ? "L" : "R"
        guard let panel = parts["arm" + name], let base = basePositions["arm" + name] else { return }
        func turn(_ angle: CGFloat, _ axis: SIMD3<Float>) -> simd_quatf { simd_quatf(angle: Float(side * angle), axis: axis) }
        let open = min(1, max(0, pose.open))
        var out: CGFloat = 0
        if let wing = parts["wing" + name], let tip = parts["tip" + name] {
            out = Self.smoothstep((open - 0.2) / 0.25)
            for node in [wing, tip] where node.isHidden != (out == 0) { node.isHidden = out == 0 }
            if out > 0 {
                let back = 1 - Self.smoothstep((open - 0.2) / 0.8) + pose.fold, size = 0.3 + 0.7 * out
                wing.simdOrientation = simd_quatf(angle: Float(pose.level), axis: [1, 0, 0])
                    * turn(pose.flap - 1.15 * back, [0, 0, 1]) * turn(0.35 * back, [0, 1, 0]) * simd_quatf(angle: Float(-pose.twist), axis: [1, 0, 0])
                tip.simdOrientation = turn(pose.bend, [0, 0, 1]) * turn(1.3 * back, [0, 1, 0])
                Self.resize(wing, to: SCNVector3(size, size, size))
            }
        }
        if panel.isHidden != (out == 1) { panel.isHidden = out == 1 }
        guard out < 1 else { return }
        let lifted = turn(pose.flap, [0, 0, 1]) * turn(-1.1 * open, [0, 1, 0]) * turn(1.35 * open, [0, 0, 1]), size = 1 - 0.4 * out
        if panel.simdOrientation != lifted { panel.simdOrientation = lifted }
        Self.place(panel, at: SCNVector3(CGFloat(base.x) - side * 1.6 * out, CGFloat(base.y), CGFloat(base.z)))
        Self.resize(panel, to: SCNVector3(size, size, size))
    }

    // MARK: 독수리의 걸음
    // 두 발을 번갈아 느긋하게 내딛는다. 가슴을 편 채 어깨를 조금씩 흔들고, 고개는 흔들지 않고 앞을 보다가 가끔 보는 사람을 곁눈질한다.
    // 딛는 발은 창이 가는 빠르기로 뒤로 보내 바닥에 붙이고, 드는 발은 다리를 접어 앞으로 옮긴다. 엉덩이와 발 사이 거리에 맞춰 다리 길이를 조금씩 바꾸므로 발이 뜨거나 미끄러지지 않는다.
    // 몸은 조금 앞으로 돌아선 채 옆으로 간다(walkYaw). 화면에서는 발이 그 각도의 사인만큼만 옆으로 움직이므로 그만큼 빨리 보낸다.
    // 배고프거나 목마르면(시무룩) 다른 종족처럼 느려진다. 먹이로 갈 때의 빠르기(초당 5.5칸)는 모든 종족이 같다.
    private func strut(_ now: CFTimeInterval, dt: CGFloat) {
        let leg = max(1, CGFloat(basePositions["legBL"]?.y ?? 2)), cycle = 2 * CGFloat.pi
        // 발을 앞뒤로 벌리는 각도와 발이 바닥에 닿아 있는 비율. 다리가 짧은 아기는 조금 더 벌린다.
        let spread: CGFloat = leg < 3 ? 0.55 : 0.5, hold: CGFloat = 0.62
        gait += (1 - gait) * min(1, dt * 7)
        // 첫걸음은 작게 시작한다. 보폭이 작으면 그만큼 발을 빨리 바꿔 디뎌야 바닥에서 미끄러지지 않는다.
        let reach = leg * sin(spread * max(0.45, gait))
        let speed = (mealWalking ? 5.5 : keyPace * stridePace * (sulky ? 26 / 45 : 1)) / sin(modelYaw + Self.walkYawExtra)
        stride += dt * cycle * speed * hold / (2 * reach)
        let u = (stride / cycle).truncatingRemainder(dividingBy: 1), sway = sin(cycle * (u - 0.06)), pitch = -0.05 * gait, twist = -0.06 * cos(cycle * u) * gait
        // 두 발이 다 바닥에 있을 때 몸이 가장 낮다.
        let dip = leg * (1 - cos(spread * 0.8)) * (1 + cos(2 * cycle * (u - 0.06))) / 2 * gait
        let hip = hipShift(pitch)
        body.position = SCNVector3(0, hip.y - dip, hip.z)
        body.eulerAngles = SCNVector3(pitch, twist, 0.045 * sway * gait)
        for (name, offset) in [("legBL", CGFloat(0)), ("legBR", 0.5)] {
            guard let node = parts[name] else { continue }
            let v = (u + offset).truncatingRemainder(dividingBy: 1), swing = max(0, (v - hold) / (1 - hold))
            // 몸을 비틀면(twist) 두 엉덩이가 앞뒤로 엇갈린다. 그만큼 되돌려 딛은 발은 그대로 둔다.
            let z = reach * (v < hold ? 1 - 2 * v / hold : 2 * Self.smoothstep(swing) - 1) * (gait < 1 ? min(1, gait * 1.4) : 1) + CGFloat(basePositions[name]?.x ?? 0) * twist
            // 뒤로 간 발은 발끝으로 바닥을 민다. 그만큼 뒤꿈치가 들린다.
            let toe = max(0, -z) * 0.3, lift = leg * 0.24 * sin(swing * .pi) * gait
            let height = leg - dip - max(lift, toe * (v < hold ? 1 : 1 - swing))
            Self.orient(node, to: SCNVector3(atan2(-z, height) - pitch, 0, 0))
            Self.resize(node, to: SCNVector3(1, hypot(z, height) / leg, 1))
        }
        for side in [-1, 1] as [CGFloat] { poseWing(side, open: 0) }
        parts["tail"]?.eulerAngles = SCNVector3(0.05 * gait, -0.1 * sway * gait, 0)
        // 앉아서 외면하던 고개로 걸으면 옆을 보고 걷는 몸에 더해져 얼굴이 뒤통수로 가려진다. 걸을 때는 앞부터 본다.
        if glance.y > 0 {
            glance = SCNVector3Zero
            nextGlance = now + .random(in: 1...2.5)
        } else if now >= nextGlance {
            let aside = glance.y > -0.2
            glance = aside ? SCNVector3(0.02, -.random(in: 0.4...0.6), 0) : SCNVector3Zero
            nextGlance = now + (aside ? .random(in: 0.9...1.6) : .random(in: 1.8...4.5))
        }
        if let head = parts["head"], !head.hasActions {
            // 어깨가 흔들려도 고개는 그대로 둔다. 턱을 조금 든다.
            if keeper != .hop { airHead = head.eulerAngles }
            let goal = SCNVector3(-pitch - 0.07 + glance.x, glance.y, 0)
            let kept = Self.approach(SCNVector3(airHead.x, airHead.y + body.eulerAngles.y, 0), goal, rate: (5, 5, 5), dt: dt)
            airHead = SCNVector3(kept.x, kept.y - body.eulerAngles.y, -body.eulerAngles.z * 0.8)
            head.eulerAngles = airHead
        }
    }

    // MARK: 올빼미의 고개와 걸음
    // 오일러 각(node.eulerAngles)과 같은 회전. SceneKit은 x, y, z 차례로 돌린다.
    private static func turned(_ e: SCNVector3) -> simd_quatf {
        simd_quatf(angle: Float(e.z), axis: [0, 0, 1]) * simd_quatf(angle: Float(e.y), axis: [0, 1, 0]) * simd_quatf(angle: Float(e.x), axis: [1, 0, 0])
    }
    // 고개를 몸이 숙이고 기운 만큼 되돌린 뒤 look만큼 돌린다. 몸이 어떻게 움직여도 얼굴은 반듯하게 떠 있다.
    private func levelHead(_ look: SCNVector3) {
        guard let head = parts["head"], !head.hasActions else { return }
        head.simdOrientation = simd_slerp(simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), body.simdOrientation.inverse, 0.92) * Self.turned(look)
    }
    // 앉기, 걷기, 날기가 서로 고개를 넘겨받을 때 이어 갈 각도. 고개에서 되읽지 않고 맡았던 쪽이 정한 값을 쓴다.
    // 90도 넘게 돌린 고개를 되읽으면 뒤집힌 각도(x±π, ±π−y, z±π)가 나와, 앞으로 돌아오는 동안 머리가 한 바퀴 굴렀다. 먹이 연출에서 되읽을 때는 도로 뒤집는다.
    private func takeHead() -> SCNVector3 {
        switch keeper {
        case .sit: return SCNVector3(headRest.x + headExtra.x, headRest.y + headExtra.y, headRest.z + headExtra.z)
        case .hop, .air: return headRest
        case .meal, nil:
            let e = parts["head"]?.eulerAngles ?? SCNVector3Zero, half = CGFloat.pi
            guard abs(e.x) > half / 2, abs(e.z) > half / 2 else { return e }
            return SCNVector3(e.x - copysign(half, e.x), copysign(half, e.y) - e.y, e.z - copysign(half, e.z))
        }
    }

    // 뒤뚱뒤뚱 걷기: 짧은 두 다리를 번갈아 내딛고, 디딘 발 위로 몸을 기우뚱 싣는다. 고개는 몸이 흔들려도 반듯하게 두고 보는 사람 쪽으로 조금 돌린다.
    // 한 걸음(발 하나를 옮기는 동안 stride가 π)에 가는 거리로 박자를 맞춰, 디딘 발이 바닥에서 미끄러지지 않는다.
    // 한참 걷다가 멈춰(stridePace가 0) 딛던 걸음을 마저 딛고, 고개를 크게 돌려 둘러본다. 먹이로 가거나 시무룩하면 천천히 걷고, 시무룩하면 고개도 떨군다.
    private func toddle(_ now: CFTimeInterval, dt: CGFloat) {
        if keeper != .hop {
            headRest = takeHead()
            gazeLead = headRest
        }
        // 한 걸음에 화면에서 옆으로 가는 거리(칸). 다리 사이가 넓을수록(클수록) 크게 딛는다. 먹이로 갈 때의 빠르기(초당 5.5칸)는 모든 종족이 같다.
        let step = 0.9 + 0.5 * abs(CGFloat(basePositions["legBR"]?.x ?? 2))
        let paused = !mealWalking && stridePace == 0
        if !paused {
            glance = SCNVector3(sulky ? 0.18 : 0.02, sulky ? 0 : -0.25, 0)
            stride += dt * .pi / step * (mealWalking ? 5.5 : keyPace * stridePace * (sulky ? 26 / 45 : 1))
        } else {
            let landing = (stride / .pi - 0.001).rounded(.up) * .pi
            if stride < landing {
                stride = min(landing, stride + dt * .pi * 3)
                // 다 멈추면 볼 곳을 하나 고른다. 보는 사람 쪽으로 크게 돌리거나, 가는 쪽을 살피며 갸웃한다.
                if stride >= landing {
                    let away = Int.random(in: 0..<3) == 0
                    glance = SCNVector3(.random(in: -0.1...0.08), away ? .random(in: 0.3...0.5) : -.random(in: 0.6...1.05), (away ? 1 : -1) * .random(in: 0.1...0.3))
                }
            }
        }
        gait = Self.approach(gait, paused ? 0 : 1, dt: dt, tau: paused ? 0.09 : 0.14)
        gaze(glance, dt: dt)
        poseToddle(step)
    }

    // 지금 박자(stride)와 걸음 크기(gait)로 몸, 두 발, 날개, 꼬리, 고개를 놓는다. stride가 0에서 π까지는 왼발을, 2π까지는 오른발을 옮긴다.
    // 디딘 발은 창이 가는 만큼 뒤로 밀려 바닥에 붙어 있고, 몸은 그 발을 축으로 기울어 조금 솟았다가 다음 발로 넘어온다. 옮기는 발 쪽 골반이 앞으로 나온다.
    private func poseToddle(_ step: CGFloat) {
        guard let hip = basePositions["legBR"] else { return }
        let wide = abs(CGFloat(hip.x)), tall = headHeight, s = sin(stride), c = cos(stride)
        let roll = -(0.16 - 0.055 * tall) * s * gait
        body.eulerAngles = SCNVector3(0.05 * gait, -0.12 * c * gait, roll)
        body.position = SCNVector3(0, wide * sin(abs(roll)), 0)
        // 발은 몸이 기울고 비틀린 만큼 되돌려 바닥에 반듯하게 놓는다. 옮기는 발은 발끝을 늘어뜨렸다가 들며 내민다.
        let undo = body.simdTransform.inverse, reach = step / 2 / max(0.4, sin(modelYaw))
        func foot(_ name: String, _ phase: CGFloat) -> SCNVector3 {
            guard let node = parts[name], let base = basePositions[name] else { return SCNVector3Zero }
            let p = phase.truncatingRemainder(dividingBy: 2 * .pi), swings = p < .pi
            let z = swings ? -reach * cos(p) : reach * (1 - 2 * (p - .pi) / .pi)
            let up = swings ? sin(p) * (0.45 + 0.4 * tall) : 0
            var place = simd_float4x4(simd_quatf(angle: Float(swings ? 0.2 * sin(2 * p) * gait : 0), axis: [1, 0, 0]))
            place.columns.3 = SIMD4(Float(base.x), Float(CGFloat(base.y) + up * gait), Float(CGFloat(base.z) + z * gait), 1)
            node.simdTransform = undo * place
            return SCNVector3(node.position.x - base.x, node.position.y - base.y, node.position.z - base.z)
        }
        places = Places(left: foot("legBL", stride), right: foot("legBR", stride + .pi))
        // 기우는 반대쪽 날개를 조금 더 벌려 균형을 잡는다. 아기는 더 크게 벌린다.
        for side in [-1, 1] as [CGFloat] { poseWing(side, open: (0.07 + 0.08 * max(0, -side * s)) * (1.25 - 0.25 * tall) * gait) }
        if let tail = parts["tail"] {
            tail.eulerAngles = SCNVector3(0, s * 0.16 * gait, 0)
            Self.resize(tail, to: SCNVector3(1, 1, 1))
        }
        levelHead(headRest)
    }

    // 편 날개 부위. 앉아 있을 때는 숨겨 두고, 크기와 자리를 잴 때(머리 위 여백, 무대 맞춤)도 넣지 않는다.
    private static let wingParts: Set<String> = ["wingL", "wingR", "tipL", "tipR"]
    private static let featherParts = wingParts.union(["armL", "armR"])

    // MARK: 새의 자세 잇기
    // 새의 몸은 앉기(sitPose), 콩콩 뛰기와 걷기(tick, strut, toddle), 날갯짓(poseAir), 먹이 연출이 번갈아 맡고, 저마다 매 프레임 자세를 처음부터 정한다.
    // 맡는 쪽이 바뀌는 프레임에는 보이던 자세와 새 자세가 다르다(기지개를 켜다 잡히기, 목욕하다 뛰기, 뛰다 말고 돌아보기).
    // 그 차이를 잡아 두었다가 0.15초에 걸쳐 줄이며 새 자세 위에 얹는다. 어디서 끊겨도 한 프레임에 튀지 않는다.
    private enum Keeper { case sit, hop, air, meal }
    // 고개와 두 발을 제자리에서 옮긴 거리(칸). 올빼미만 쓴다. 고개를 들어 올리는 버릇, 돌아앉거나 걸으며 옮기는 발, 고개를 젖혀 삼키기다. 다른 새는 늘 0이다.
    private struct Places {
        var head = SCNVector3Zero, left = SCNVector3Zero, right = SCNVector3Zero
        func adding(_ other: Places, _ w: CGFloat) -> Places {
            func sum(_ a: SCNVector3, _ b: SCNVector3) -> SCNVector3 { SCNVector3(a.x + b.x * w, a.y + b.y * w, a.z + b.z * w) }
            return Places(head: sum(head, other.head), left: sum(left, other.left), right: sum(right, other.right))
        }
        var mirrored: Places {
            func flip(_ a: SCNVector3) -> SCNVector3 { SCNVector3(-a.x, a.y, a.z) }
            return Places(head: flip(head), left: flip(right), right: flip(left))
        }
    }
    private struct BirdPose {
        // 몸, 고개, 꼬리, 두 다리의 회전과 크기.
        var turns: [simd_quatf]
        var sizes: [SIMD3<Float>]
        // 바닥에서 뜬 높이(sway, bounce, body를 더한 값)와 몸이 앞뒤(slide), 옆(aside)으로 옮긴 거리.
        var height: CGFloat
        var slide: CGFloat
        var aside: CGFloat
        var wings: Wings
        var places: Places

        // 거울상이 바뀌면 좌우가 바뀐다. 회전은 y와 z를 뒤집고 다리와 날개는 서로 바꾼다.
        mutating func mirror() {
            turns = turns.map { simd_quatf(ix: $0.imag.x, iy: -$0.imag.y, iz: -$0.imag.z, r: $0.real) }
            turns.swapAt(3, 4)
            sizes.swapAt(3, 4)
            aside = -aside
            wings = Wings(left: wings.right, right: wings.left)
            places = places.mirrored
        }
    }
    private static let carryTime: CGFloat = 0.15
    private var birdNodes: [SCNNode?] { [body, parts["head"], parts["tail"], parts["legBL"], parts["legBR"]] }

    private func birdPose(_ nodes: [SCNNode?], wings: Wings, places: Places) -> BirdPose {
        BirdPose(turns: nodes.map { $0?.simdOrientation ?? simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }, sizes: nodes.map { $0?.simdScale ?? .one },
                 height: CGFloat(sway.position.y) + CGFloat(bounce.position.y) + CGFloat(body.position.y), slide: CGFloat(body.position.z), aside: CGFloat(body.position.x), wings: wings, places: places)
    }

    // 고개와 올빼미의 두 발을 제자리에서 옮긴 만큼 놓는다. 고개에는 목을 뺀 거리(neckOut)와 자판을 밟으며 내린 거리(bobbed)도 더한다.
    private func layPlaces(_ pose: Places) {
        if let head = parts["head"], let base = basePositions["head"] {
            Self.place(head, at: SCNVector3(base.x + pose.head.x, base.y + neckOut.y - bobbed + pose.head.y, base.z + neckOut.x + pose.head.z))
        }
        guard keyToddles else { return }
        for (name, move) in [("legBL", pose.left), ("legBR", pose.right)] {
            guard let leg = parts[name], let base = basePositions[name] else { continue }
            Self.place(leg, at: SCNVector3(base.x + move.x, base.y + move.y, base.z + move.z))
        }
    }

    // 프레임 끝에 부른다. 이번 프레임의 자세 위에 남은 차이를 얹고 날개를 넣는다. 얹은 높이를 돌려준다(그림자).
    // 먹이 연출은 몸을 동작(SCNAction)으로 옮기고 보이던 자세에서 이어 가므로(restPose), 그동안은 날개와 다리, 꼬리 크기만 잇는다.
    // 갈매기는 PetGull이 제 자세에서 이어 가므로 건드리지 않는다.
    @discardableResult
    private func carryPose(_ now: CFTimeInterval, dt: CGFloat, by owner: Keeper) -> CGFloat {
        guard keyFlies, !keyIsSleep, gull == nil else { return 0 }
        defer { if keyHops { lightBelly() } }
        // 자판을 밟는 동안 몸이 들썩여도 고개는 제자리에 있다(PetTread.bob). 머리가 목 갈기 속에서 몸과 반대로 움직인다.
        // 밟다가 들리거나 먹이를 받으면 그만큼을 목(neckOut)이 이어받아 짧게 되돌린다.
        if owner != .sit { neckOut.y -= bobbed }
        bobbed = owner == .sit ? tread.bob : 0
        neckOut = CGPoint(x: Self.approach(neckOut.x, neckGoal.x, dt: dt, tau: 0.02), y: Self.approach(neckOut.y, neckGoal.y, dt: dt, tau: 0.02))
        if neckGoal == .zero, max(abs(neckOut.x), abs(neckOut.y)) < 0.001 { neckOut = .zero }
        layPlaces(places)
        let nodes = birdNodes
        // 먹이 연출의 동작은 크기를 건드리지 않는다. 지난 프레임에 얹은 크기를 지우고 다시 얹는다.
        if owner == .meal { for node in nodes.dropFirst(2) { node?.simdScale = .one } }
        let raw = birdPose(nodes, wings: wings, places: places)
        if let before = shownPose, let last = keeper, last != owner || splicing {
            carry = (BirdPose(turns: zip(before.turns, raw.turns).map { $0 * $1.inverse }, sizes: zip(before.sizes, raw.sizes).map { $0 - $1 },
                              height: before.height - raw.height, slide: before.slide - raw.slide, aside: before.aside - raw.aside, wings: before.wings.adding(raw.wings, -1), places: before.places.adding(raw.places, -1)), now - Double(dt))
        }
        keeper = owner
        splicing = false
        let left = carry.map { 1 - Self.smoothstep(CGFloat(now - $0.at) / Self.carryTime) } ?? 0
        guard left > 0, let gap = carry?.gap else {
            carry = nil
            layWings(raw.wings)
            shownPose = raw
            return 0
        }
        let still = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        for (index, node) in nodes.enumerated() {
            guard let node else { continue }
            if index > 0 { node.simdScale = raw.sizes[index] + gap.sizes[index] * Float(left) }
            // 몸에는 다음 짓을 기다리는 동작이 늘 걸려 있다. 자세를 옮기는 동작은 먹이 연출에서만 건다.
            guard index == 0 ? owner != .meal : !node.hasActions else { continue }
            node.simdOrientation = simd_slerp(still, gap.turns[index], Float(left)) * raw.turns[index]
        }
        var lifted: CGFloat = 0
        if owner != .meal {
            lifted = gap.height * left
            body.position.y += lifted
            body.position.z += gap.slide * left
            body.position.x += gap.aside * left
            // 앉은 몸은 바뀔 때만 다시 쓰므로(sitPose) 다음 프레임에 새로 쓰게 비운다.
            tiltWritten = SCNVector3(9, 9, 9)
            liftWritten = .infinity
        }
        let shown = raw.wings.adding(gap.wings, left), moved = raw.places.adding(gap.places, left)
        layWings(shown)
        layPlaces(moved)
        shownPose = birdPose(nodes, wings: shown, places: moved)
        return lifted
    }

    private func dropCarry() {
        keeper = nil
        shownPose = nil
        carry = nil
        splicing = false
        nextAct = nil
        wings = Wings()
        places = Places()
        neckOut = .zero
        bobbed = 0
        light(0)
    }

    // 날거나 들린 새는 몸을 뒤로 젖혀 배의 단마다 밑면이 앞에서 보인다. 밑면은 진한 그늘빛만 받아 흰 배에 어두운 줄이 층층이 그어졌다.
    // 젖힌 만큼 그늘빛을 배 색으로 밝힌다. 바닥을 쪼느라 숙인 흰 얼굴과 앉아서 편 날개의 아랫면도 시커멓게 죽지 않게 절반쯤 밝힌다.
    // 바로 서서 날개를 접은 몸은 다른 종족과 같은 그늘 그대로다.
    private func lightBelly() {
        // 몸 앞쪽(+z)이 위를 보는 만큼이 젖힌 정도, 고개 앞쪽이 아래를 보는 만큼이 숙인 정도다.
        let front = SIMD3<Float>(0, 0, 1), chest = body.simdOrientation, face = parts["head"]?.simdOrientation ?? simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        let back = CGFloat(chest.act(front).y), bow = -CGFloat((chest * face).act(front).y)
        let open = max(shownPose?.wings.left.open ?? 0, shownPose?.wings.right.open ?? 0)
        light(max(Self.smoothstep(back / 0.43), 0.6 * Self.smoothstep((bow - 0.1) / 0.4), 0.7 * Self.smoothstep((open - 0.2) / 0.25)))
    }

    private func light(_ amount: CGFloat) {
        let step = (amount * 50).rounded() / 50
        guard step != underglow else { return }
        underglow = step
        shadeGround()
    }

    private func shadeGround() {
        ground.light?.color = underglow > 0 ? shade.ground.blended(withFraction: underglow, of: shade.belly) ?? shade.ground : shade.ground
        ground.light?.intensity = Self.groundLight * (1 + 0.35 * underglow)
    }

    // 거울상이 바뀌는 프레임에 새의 자세를 뒤집어 보이던 모습 그대로 잇는다. 고개는 부르는 쪽(mirrorForYaw)이 뒤집는다.
    private func mirrorBird() {
        airHead = Self.mirrored(airHead)
        airRoll = -airRoll
        wings = Wings(left: wings.right, right: wings.left)
        places = places.mirrored
        shownPose?.mirror()
        carry?.gap.mirror()
        if keyToddles {
            // 올빼미는 걷고 나는 동안에도 고개를 따로 돌린다(headRest). 앉아 있을 때의 headRest는 turnOver가 바꾼다.
            gazeLead = Self.mirrored(gazeLead)
            nodLean = (-nodLean.lead, -nodLean.now)
            if !sitPosing { headRest = Self.mirrored(headRest) }
        }
        guard mealID == nil || mealWalking else { return }
        for node in [body, parts["tail"]] {
            guard let node else { continue }
            node.eulerAngles = Self.mirrored(node.eulerAngles)
        }
        body.position.x = -body.position.x
        // 돌아서며 떼던 발과 자판을 밟던 발이 반대쪽 발로 옮겨 가지 않게 한다.
        waddlePhase += .pi
        tread.mirror()
        tiltWritten = SCNVector3(9, 9, 9)
        if let left = parts["legBL"], let right = parts["legBR"] {
            (left.eulerAngles, right.eulerAngles) = (Self.mirrored(right.eulerAngles), Self.mirrored(left.eulerAngles))
            (left.scale, right.scale) = (right.scale, left.scale)
        }
    }

    // 콩 뛰어 발이 떠 있거나 구르는 중.
    private var midHop: Bool { keyHops && keyIsWalk && !aloft && stride > 0 }
    // 편 날개가 보이는 중.
    private var wingsOut: Bool { keyFlies && !keyIsSleep && max(shownPose?.wings.left.open ?? 0, shownPose?.wings.right.open ?? 0) > 0.2 }

    // 좌우를 바꾼 각도. 거울상 안에서 이 각도로 두면 화면에는 바꾸기 전과 같은 쪽으로 보인다.
    private static func mirrored(_ a: SCNVector3) -> SCNVector3 { SCNVector3(a.x, -a.y, -a.z) }

    private static func mirrored(_ pose: WorkAngles) -> WorkAngles {
        (mirrored(pose.head), mirrored(pose.armR), mirrored(pose.armL), pose.lift)
    }

    // 앉아서 돌아보다 거울상이 바뀌는 순간, 화면에 보이던 고개, 손, 꼬리, 몸 기울기가 그대로 이어지게 좌우를 바꾼다.
    // 전에는 고개의 지금 각도만 뒤집고 바탕 자세와 버릇은 두어, 다음 프레임에 갸웃한 고개가 반대쪽으로 27도까지 꺾이고
    // 흔들던 손이 반대쪽 손으로 옮겨 갔다. 바탕화면 펫을 빠르게 세 번 누르면 늘 보였다(EOLLA-367).
    private func turnOver() {
        poseSide = -poseSide
        headRest = Self.mirrored(headRest)
        headExtra = Self.mirrored(headExtra)
        gazeRest = Self.mirrored(gazeRest)
        armRest = (Self.mirrored(armRest.right), Self.mirrored(armRest.left))
        workTail = -workTail
        workOut = Self.mirrored(workOut)
        if let fade = workSwitch { workSwitch = (Self.mirrored(fade.from), fade.at, fade.length) }
        workAway.toggle()
        if let head = parts["head"], !head.hasActions { head.eulerAngles = Self.mirrored(head.eulerAngles) }
        // 새의 날개, 꼬리, 몸, 다리는 mirrorBird가 바꾼다.
        guard !keyFlies else { return }
        if let armL = parts["armL"], let armR = parts["armR"], !armL.hasActions, !armR.hasActions {
            (armL.eulerAngles, armR.eulerAngles) = (Self.mirrored(armR.eulerAngles), Self.mirrored(armL.eulerAngles))
        }
        if let tail = parts["tail"], !tail.hasActions { tail.eulerAngles = Self.mirrored(tail.eulerAngles) }
        if !body.hasActions || !SCNVector3EqualToVector3(tiltWritten, SCNVector3Zero) {
            tiltWritten = Self.mirrored(tiltWritten)
            body.eulerAngles = tiltWritten
        }
    }

    // MARK: 갈매기 (docs/eolla-rules.md 7-7절)
    // 목이 세 마디라 부위마다 동작을 거는 대신 온몸의 자세를 PetGull이 한 번에 만든다.
    // 장면은 지금 하는 일(PetGull.Cue)을 알려 주고, 받은 자세를 부위에 넣는다. 몸이 향하는 쪽(yaw), 떠 있는 높이(raise), 하트와 음표 같은 효과만 장면이 맡는다.

    // 모델을 새로 세웠으면 지금 기분의 자세에서 시작한다. 늘 선 자세에서 시작하면 자는 갈매기를 처음 보여 줄 때마다 스르르 눕는다.
    private func settleGull(_ model: VoxelModel) {
        guard model.gait == "swagger", let rig = PetGull.Rig(model) else { return }
        var fresh = PetGull(rig, clock: .random(in: 0...60))
        _ = fresh.still(restingCue(asleep: model.id.hasSuffix("-sleep")))
        gull = fresh
        gullShown = nil
        placeGull()
    }

    // 움직임 줄이기와 가만히 둔 펫에서는 프레임 구동이 없다. 지금 하는 일의 자세로 바로 세워 둔다. 맥북 앞에서는 화면을 보며 멈춰 있다.
    private func stillGull() {
        guard let rig = gull?.rig else { return }
        var cue = restingCue(asleep: keyIsSleep)
        cue.petted = livePetting
        if laptop != nil { (cue.work, cue.desk) = (.thinking, desk) }
        var fresh = PetGull(rig)
        _ = fresh.still(cue)
        gull = fresh
        gullShown = nil
        placeGull()
    }

    private func restingCue(asleep: Bool) -> PetGull.Cue {
        var cue = PetGull.Cue()
        guard mealID == nil else { return cue }
        cue.asleep = asleep || liveMood == .asleep
        cue.dozing = liveMood == .sleepy
        cue.cold = liveMood == .cold
        cue.hot = liveMood == .warm
        cue.sulky = !craving.isEmpty && !cue.asleep
        return cue
    }

    // 지금 자세를 부위에 넣는다. 몸 크기(scale)는 나타나기 연출이 쓰므로 건드리지 않는다.
    private func placeGull() {
        guard let gull, gull.pose != gullShown else { return }
        poseGull(gull.pose, gull.rig)
        gullShown = gull.pose
    }
    private func poseGull(_ pose: PetGull.Pose, _ rig: PetGull.Rig) {
        let whole = PetGull.place(pose, on: rig) { name, joint in
            guard let node = parts[name] else { return }
            if node.isHidden != joint.hidden { node.isHidden = joint.hidden }
            // 아랫부리와 날개 끝은 부모에 붙은 자리 그대로다.
            if joint.position != .zero { node.simdPosition = joint.position }
            node.simdOrientation = joint.rotation
            node.simdScale = joint.scale
        }
        body.simdPosition = whole.position
        body.simdOrientation = whole.rotation
    }

    // 반듯이 선 자세로 잠깐 바꿔 크기를 측정하고 되돌린다.
    private func standingStill<T>(_ measure: () -> T) -> T {
        guard let gull else { return measure() }
        poseGull(PetGull.Pose(), gull.rig)
        defer { poseGull(gull.pose, gull.rig) }
        return measure()
    }

    // 이번 프레임에 하는 일을 모아 자세를 만들고 부위에 넣는다. 깃털을 부풀린 정도를 돌려준다(stepRest).
    // 먹이 연출 중(busy)에는 연출의 동작이 몸을 돌리므로, wantYaw는 고개가 먼저 돌아볼 쪽을 정하는 데만 쓴다.
    private func stepGull(_ now: CFTimeInterval, t: CGFloat, dt: CGFloat, busy: Bool, wantYaw: inout CGFloat) -> CGFloat {
        guard gull != nil else { return 1 }
        let held = liveMood == .held, eating = mealID != nil, strolling = keyIsWalk && !busy && !aloft && !held && landingUpdate == nil
        var cue = PetGull.Cue()
        cue.asleep = !eating && (keyIsSleep || liveMood == .asleep)
        cue.dozing = eating ? mealCrouch : liveMood == .sleepy
        cue.cold = !eating && liveMood == .cold
        cue.hot = !eating && liveMood == .warm
        cue.sulky = !eating && sulky
        let lying = cue.asleep || cue.dozing

        // 쓰다듬기: 눈을 감고(stepLids) 기대며 하트가 떠오른다. 졸거나 잘 때는 자세는 그대로 두고 하트만 떠오른다.
        cue.petted = livePetting && !busy && !strolling && !aloft
        if cue.petted { floatHeart(now) }

        // 맥북 앞: 부리로 자판을 쫀다. 쓰다듬는 동안은 고개를 들고 멈춘다.
        let working = laptop != nil && !aloft && !busy ? liveWork : nil
        if laptop != nil { cue.desk = desk }
        if let working, !cue.petted {
            cue.work = working == .typing ? .typing : working == .fast ? .fast : .thinking
            if working != .thinking, now >= nextScribble {
                nextScribble = now + (working == .fast ? 0.1 : 0.28)
                laptop?.scribble()
            }
        }

        // 버릇과 먹는 동작. 다른 일이 생기면 바로 끝내고, 하던 자세는 PetGull이 0.25초에 걸쳐 거둔다.
        if let name = quirk {
            let clock = now - quirkStart
            if quirkCut != nil || cue.petted || working != nil || lying || strolling || aloft || eating || clock >= PetGull.lengths[name] ?? 0 {
                endQuirk()
            } else {
                cue.act = PetGull.Act(name: name, start: quirkStart, clock: Float(clock), aside: Float(max(-0.5, min(0.5, yaw * mirrorSide))))
                // 깃을 고르는 동안은 눈을 감는다.
                habitShut = name == "groom" && clock >= 0.7 && clock < 2.9
            }
        }
        if eating, let act = mealAct, now - act.at < PetGull.lengths[act.name] ?? 0 {
            cue.act = PetGull.Act(name: act.name, start: act.at, clock: Float(now - act.at), dish: act.dish, floor: mealFloor)
        }
        // 자는 동안 20에서 60초마다 꼬리를 한 번 턴다. 떠는 동안만 그리는 장 수를 올린다.
        if cue.asleep, !livePetting {
            if twitchAt == 0 || now > twitchAt + 1.4 { twitchAt = now + .random(in: 20...60) }
            if now >= twitchAt {
                cue.act = PetGull.Act(name: "waggle", start: twitchAt, clock: Float(now - twitchAt))
                if boostUntil < now + 0.2 { boost(0.5) }
            }
        } else {
            // 깨어 있는 동안 지난 때는 버린다. 남겨 두면 마침 그때 다시 잠들면 털던 중간부터 시작해 고개가 한 프레임에 튀었다.
            twitchAt = 0
        }
        if stretchAt != nil, stretchCut == nil, cue.petted || working != nil || strolling || aloft { stretchCut = now }
        cue.stretch = Float(stretchReach(now))

        // 바라보는 쪽과 고개.
        var look = SCNVector3Zero
        if aloft {
            let fuss = held ? heldFuss(now) : 0
            var roll: CGFloat = 0
            if held {
                // 들면 긴 날개를 저으며 다리를 버둥거리다가 바람을 탄다. 끌면 그쪽으로 몸을 돌려 기울인다.
                flail += dt * (0.55 + 0.45 * fuss)
                wantYaw = restYaw(key) * 0.5 * (1 - abs(drift)) + drift * 1.1 + sin(t * 2.5) * 0.06
                roll = sin(t * 2.2) * (0.04 + 0.06 * air.arch) - drift * mirrorSide * 0.3
                look = SCNVector3(0.04, 0, sin(t * 3 + 1) * 0.06)
            } else {
                // 옆으로 날 때도 긴 날개 둘이 다 보이게 비스듬히 난다. 제자리에서 바람을 탈 때는 거의 앞을 본다.
                // 바람을 타는 동안(arch)은 몸을 조금 더 이쪽으로 돌리고 보는 사람 쪽 날개를 조금 내려 날개 윗면을 보이며, 고개를 돌려 이쪽을 본다.
                let seat = facing * CGFloat(Self.model(Self.baseID(key))?.yaw ?? 0.5)
                wantYaw = running ? (heading == nil ? walkSide * (0.95 - 0.25 * air.arch) : walkYaw()) : flutter != nil ? seat * 0.5 : seat
                if running, heading == nil {
                    roll = (0.2 + sin(t * 1.9) * 0.07) * air.arch
                    look = SCNVector3(0.06 * air.arch, -0.27 * air.arch, 0.05 * air.arch)
                } else {
                    roll = sin(t * 2.3) * 0.07 * air.arch
                }
            }
            airRoll = Self.approach(airRoll, roll, dt: dt, tau: 0.06)
            // 날아오를 때와 제자리에서 바람을 탈 때, 들렸을 때 끼룩거린다. 눈 오는 날 가볍게 뛸 때는 조용하다.
            var cry: (name: String, clock: Double)?
            if held { cry = ("held", now - heldAt) } else if let trip { cry = ("flight", trip.time) } else if let flutter, flutter.plan.air > 1 { cry = ("hover", flutter.time) }
            if let cry { sound(cry.name, cry.clock) }
            cue.air = PetGull.Air(pitch: Float(air.pitch), legs: Float(air.legs), tail: Float(air.tail), fan: Float(air.fan),
                                   open: Float(min(air.open, displayOnly && fitted != nil ? 0.8 : 1)), flap: Float(air.flap), beat: Float(air.reach), twist: Float(air.twist),
                                   crouch: Float(air.crouch), neck: Float(air.neck), run: Float(air.run), arch: Float(air.arch), phase: Float(wingPhase), up: Float(Self.smoothstep(raise / 1.5)),
                                   roll: Float(airRoll), kick: held ? Float(0.12 + 0.4 * fuss) : 0, paddle: Float(flail * 9),
                                   look: SIMD3(Float(look.x), Float(look.y), Float(look.z)), call: cry.map { PetGull.call($0.name, Float($0.clock)) } ?? 0)
        } else {
            if strolling {
                wantYaw = walkYaw()
                // 바탕화면 창이 가는 빠르기(초당 칸)대로 걷는다. 먹이로 갈 때는 초당 5.5칸이다.
                cue.walking = mealWalking || stridePace > 0 && !running
                cue.speed = Float(mealWalking ? 5.5 : DesktopPetController.pace(runs: false, sulky: sulky, walk: Self.pace(key)) * stridePace * 2 * CGFloat(camera.camera?.orthographicScale ?? 19.5) / 180)
            } else if laptop != nil {
                wantYaw = workSide * modelYaw * Self.workTurn
            } else if busy {
                if let glance = mealGlance { look = SCNVector3(0.1, glance.to * mirrorSide, 0) }
            } else if liveMood.roams, !still, !lying, !cue.petted {
                // 스스로 볼 곳을 고르고(attention) 고개를 돌려 둘러본다(glanceAround). 비가 오면 고개를 들어 비를 구경한다.
                let gaze = attention(now, rest: wantYaw)
                wantYaw = gaze.yaw
                if sulky { glance = SCNVector3Zero } else { glanceAround(now) }
                look = SCNVector3(gaze.pitch * (sulky ? 0.4 : 1) + (liveMood == .rainy ? -0.1 : 0) + glance.x, glance.y, headTilt * (sulky ? 0.5 : 1))
            }
            // 고른 짓은 다 돌아선 뒤에 한다. 그사이 다른 일이 생기면 하지 않는다(sitPose와 같다).
            if let act = nextAct {
                if cue.petted || working != nil || lying { nextAct = nil } else if abs(wantYaw - yaw) < 0.12 { nextAct = nil; playQuirk(act) }
            }
            // 몸을 돌리기 전에 고개가 먼저 그쪽을 본다.
            if !spinActive { look.y += max(-0.6, min(0.6, (wantYaw - yaw) * mirrorSide * 0.8)) }
            cue.turning = Float(busy ? (yaw - gullYaw) / max(dt, 0.001) : spinActive ? 0 : yawSpeed)
        }
        cue.look = SIMD3(Float(look.x), Float(max(-0.9, min(0.9, look.y))), Float(look.z))
        if let act = cue.act { sound(act.name, Double(act.clock)) }
        gullYaw = yaw
        let pose = gull?.step(cue, dt: Float(dt)) ?? PetGull.Pose()
        placeGull()
        holdMorsel(PetGull.morsel(cue.act), flown: PetGull.tossed(cue.act))
        return CGFloat(pose.puff)
    }

    // 외칠 때마다 부리 앞에 음표를 하나씩 띄운다. 처음부터 다시 외치면 세던 것도 처음부터 다시 센다.
    private func sound(_ name: String, _ clock: Double) {
        guard let calls = PetGull.calls[name], let first = calls.first else { return }
        if clock < first { cries = 0 }
        guard cries < calls.count, clock >= calls[cries] else { return }
        cries += 1
        singNote(fan: cries % 2 == 0 ? 1 : -1)
    }

    // 갈매기가 쉬는 동안 할 짓. 자주 하는 짓은 여러 번 적는다. 시무룩하면 먹을 것을 조르거나 발을 굴러 바닥을 뒤지고, 추우면 한 발을 깃 속에 넣고 선다.
    // 비나 눈이 오면 더 자주 턴다. 제자리에서 바람 타기는 관리 창과 도감에서만 한다(birdMoment와 같다).
    private func gullMoment() -> String {
        let young = gull?.rig.stage != "grown"
        var list = sulky ? ["plead", "plead", "paddle", "peek"]
            : liveMood == .cold ? ["oneleg", "oneleg", "shake", "groom", "paddle"]
            : ["longcall", "longcall", "longcall", "paddle", "paddle", "peek", "peek", "groom", "groom", "oneleg", "waggle", "shake", "lunge", "stretch"]
        if !sulky, liveMood != .cold { list += young ? ["plead", "plead"] : ["longcall"] }
        if !sulky, liveMood == .rainy || liveMood == .snowy { list += ["shake", "shake", "waggle"] }
        if displayOnly, !sulky { list += ["flutter", "flutter", "flutter"] }
        return list.filter { $0 != lastMoment }.randomElement() ?? "longcall"
    }

    // 갈매기가 angle만큼 돌아선 채 고개를 숙이면 부리 끝(bite칸 앞)이 닿는 바닥의 자리. 바닥은 앞쪽일수록 화면에서 조금 아래에 있다(기울기 0.22).
    // floor는 그 자리가 갈매기의 발밑보다 높은 정도다(갈매기 몸의 좌표). 몸은 앞으로 기울인 다음에 옆으로 돌리므로,
    // 옆을 보고 발밑 높이까지 숙이면 부리가 바닥 아래로 내려가 음식을 뚫고 나왔다(어른은 1.7칸). 그만큼 덜 숙인다.
    static func mealSpot(bite: CGFloat, angle: CGFloat) -> (point: SCNVector3, floor: Float) {
        let point = SCNVector3(bite * sin(angle), -bite * cos(angle) * sin(0.22), bite * cos(angle) * cos(0.22)), stance = SCNNode()
        stance.eulerAngles = SCNVector3(0.22, angle, 0)
        return (point, Float(stance.convertPosition(point, from: nil).y))
    }

    // 갈매기가 먹는 차례. 자세는 PetGull이 만들고(mealAct) 여기서는 때를 맞춰 음식을 줄이고 효과를 띄운다.
    // 새는 씹지 못하므로 간식은 부리로 물고 고개를 젖혀 통째로 넘긴다. 두 번에 나눠 먹고, 물은 다른 종족처럼 세 번 숙여 마신다.
    // 새우 과자(toss)는 봉지에서 하나씩 튀어 오르고, 갈매기가 뛰어올라 공중에서 받아먹는다.
    private func gullEats(_ meal: PetMeal, model: FoodModel, food node: SCNNode, scale k: CGFloat, drink: Bool) async {
        let pause = { (seconds: Double) in await self.mealContinues(after: seconds, id: meal.id) }
        let act = { (name: String) -> Double in
            self.mealAct = (name, CACurrentMediaTime(), (model.dish ?? 0) * Float(k))
            return PetGull.lengths[name] ?? 1
        }
        if meal.reaction == .full {
            // 배부름: 냄새만 맡고 고개를 돌려 도리도리한다. 음식은 먹지 않고 사라진다.
            let long = act("sniff")
            guard await pause(0.9) else { return }
            node.runThenRemove(.scale(to: 0.01, duration: 0.35))
            guard await pause(long - 0.9) else { return }
            endMeal(sitting: true)
            return
        }
        if model.toss != nil {
            let one = act("snatch") / 2, pop = Double(PetGull.pop), snap = Double(PetGull.snap)
            hold(model)
            for bite in 0..<2 {
                // 과자를 튕겨 올리는 순간 봉지가 들썩이고, 비운 만큼 줄어든다.
                guard await pause(pop) else { return }
                let full = k * (bite == 0 ? 1 : 0.8)
                play(node, .sequence([.scale(to: full * 1.14, duration: 0.07), .scale(to: full * 0.8, duration: 0.14)]))
                guard await pause(snap - pop) else { return }
                if let head = parts["head"], let rig = gull?.rig {
                    effects.twinkle(around: head.convertPosition(SCNVector3(rig.bill), to: scene.rootNode), radius: 2, count: 3, size: 0.6)
                }
                if bite == 1 {
                    node.runThenRemove(.scale(to: 0.01, duration: 0.25))
                    food = nil
                }
                guard await pause(one - snap) else { return }
            }
        } else {
            // 한 번 물 때마다 간식이 줄고, 문 조각은 넘길 때까지 부리에 보인다. 물그릇은 세 모금째에 부리를 떼며 치운다.
            let long = act(drink ? "sip" : "munch"), empty = drink ? PetGull.drained : PetGull.grab + long / 2
            if !drink { hold(model) }
            guard await pause(PetGull.grab) else { return }
            if !drink { play(node, .scale(to: k * 0.6, duration: 0.1)) }
            guard await pause(empty - PetGull.grab) else { return }
            node.runThenRemove(.scale(to: 0.01, duration: drink ? 0.3 : 0.1))
            food = nil
            guard await pause(long - empty) else { return }
        }
        // 눈을 감고 고개를 갸웃하며 음미한다. 좋아하는 간식이면 떠올라 바람을 타거나 하늘을 보며 끼룩끼룩 외친다.
        shutForMeal(true)
        guard await pause(act("savor")) else { return }
        guard meal.reaction == .favorite else {
            endMeal(sitting: true)
            return
        }
        let reaction: Double
        if meal.variant == 0 {
            shutForMeal(false)
            startFlutter()
            reaction = flutter?.plan.length ?? 0
            burstAround()
        } else {
            effects.twinkle(around: anchor(0.6), radius: halfWidth + 1.5, count: 7, size: 0.9)
            reaction = act("cheer")
        }
        guard await pause(reaction + 0.05) else { return }
        endMeal(sitting: true)
    }

    // 부리에 물 조각을 만든다. 골이 진 짧은 막대이고, 색은 음식 모델에 적힌 조각 색(piece)이다. 튀어 오르는 과자면 봉지에서 나오는 자리(toss)도 적어 둔다.
    private func hold(_ model: FoodModel) {
        morsel?.node.removeFromParentNode()
        guard let head = parts["head"], let rig = gull?.rig, let colors = model.piece?.map(PetOutfits.color), let main = colors.first, let ridge = colors.last else { return }
        let node = SCNNode()
        for (z, width, length, color) in [(0, 0.8, 2.6, main)] + [-0.8, 0, 0.8].map({ ($0, 0.92, 0.26, ridge) }) as [(CGFloat, CGFloat, CGFloat, NSColor)] {
            let box = SCNBox(width: width, height: width, length: length, chamferRadius: 0)
            box.firstMaterial?.lightingModel = .lambert
            box.firstMaterial?.diffuse.contents = color
            let part = SCNNode(geometry: box)
            part.position.z = z
            part.categoryBitMask = PetEffects.foodMask
            node.addChildNode(part)
        }
        node.isHidden = true
        head.addChildNode(node)
        morsel = (node, 0.5 + 0.5 * rig.size, model.toss.map { SIMD3($0[0], $0[1], $0[2]) })
        holdMorsel(0, flown: 1)
    }

    // 조각을 부리 끝에 둔다. flown이 1보다 작으면 봉지에서 부리까지 날아오는 중이다. 빙글빙글 돌며 부리보다 조금 높이 솟았다가 떨어진다.
    // 늘 지금 부리 끝의 자리를 향해 날아가므로 갈매기가 어디까지 뛰어올랐든 정확히 부리에 물린다.
    private func holdMorsel(_ size: Float, flown: Float) {
        guard let morsel, let head = parts["head"], let rig = gull?.rig else { return }
        let hidden = size < 0.02
        if morsel.node.isHidden != hidden { morsel.node.isHidden = hidden }
        guard !hidden else { return }
        var spot = rig.bill + [0, -0.3, 0.5]
        if flown < 1, let from = morsel.from, let food {
            let start = food.simdConvertPosition(from, to: nil), end = head.simdConvertPosition(spot, to: nil)
            var now = start + (end - start) * flown
            now.y += 4 * max(1, 0.43 * (end.y - start.y)) * flown * (1 - flown)
            spot = head.simdConvertPosition(now, from: nil)
        }
        morsel.node.simdPosition = spot
        morsel.node.simdOrientation = simd_quatf(angle: 0.35 - 9 * (1 - flown), axis: [1, 0, 0]) * simd_quatf(angle: 1.2 * (1 - flown), axis: [0, 1, 0])
        morsel.node.simdScale = SIMD3(repeating: size * morsel.size)
    }

    #if DEBUG
    // 확인용 렌더링과 상태 검사가 지금 자세를 읽는다.
    var debugGull: PetGull? { gull }
    #endif

    // 앉은 몸(졸 때 포함)의 고개, 팔, 꼬리, 몸 기울기와 높이를 맞추고, 털을 부풀린 정도(bounce 크기 배율)를 돌려준다.
    // 시선, 졸기, 쓰다듬기, 맥북, 품종 버릇, 기지개, 기뻐서 갸웃은 서로 덮어쓰지 않고 세기(0에서 1)로 섞는다.
    // 전에는 쓰다듬기가 시작하고 끝날 때마다 animate가 자세를 0으로 되돌리고 동작을 처음부터 다시 걸어,
    // 버릇, 기지개, 하품 도중에 쓰다듬으면 고개와 팔, 몸 크기가 한 프레임에 툭 바뀌었다(사용자 제보).
    // 고개와 팔은 바탕 자세(headRest, armRest)를 목표로 천천히 옮기고, 빠른 움직임(버릇, 기지개, 갸웃)은 그 위에 더한다.
    // resume이면(지난 프레임에 들렸거나, 먹었거나, 걸었으면) 부위의 지금 각도에서 이어 간다.
    private func sitPose(_ now: CFTimeInterval, t: CGFloat, dt: CGFloat, dozing: Bool, resume: Bool, wantYaw: inout CGFloat) -> CGFloat {
        let head = parts["head"], armL = parts["armL"], armR = parts["armR"], tail = parts["tail"]
        let fresh = resume || poseBody !== body
        if fresh {
            poseBody = body
            headRest = keyToddles ? takeHead() : head?.eulerAngles ?? SCNVector3Zero
            gazeLead = headRest
            headExtra = SCNVector3Zero
            nodLean = (0, 0)
            armRest = (armL?.eulerAngles ?? SCNVector3Zero, armR?.eulerAngles ?? SCNVector3Zero)
            tiltWritten = body.eulerAngles
            liftWritten = body.position.y
            workTail = tail?.eulerAngles.y ?? 0
            // 새가 쪼아 먹다 그만두면 숙인 몸을 그 각도에서 이어 편다.
            workLean = keyFlies ? body.eulerAngles.x : 0
            // 돌아서다 걷거나 날았거나 다른 펫으로 바뀌었으면 떼던 발은 잊는다. 남겨 두면 새로 앉은 몸이 기운 채 시작했다.
            waddle = 0
            waddlePhase = 0
            nodAt = -10
            yawnAt = -10
            poseSide = 1
        }
        sitPosing = true
        // 쓰다듬기: 눈을 감고 손 쪽으로 고개를 기울이며 몸을 살살 기댄다. 꼬리를 빠르게 살랑인다. 받기 시작하면 0.25초, 끝나면 0.35초에 걸쳐 옮긴다.
        // 졸 때 쓰다듬으면 자세는 그대로 두고 하트만 떠오른다.
        let petting = livePetting && !dozing
        petRamp = petting ? min(1, petRamp + dt / 0.25) : max(0, petRamp - dt / 0.35)
        let pet = Self.smoothstep(petRamp)
        if livePetting { floatHeart(now) }
        let working = laptop != nil ? liveWork : nil
        // 쓰다듬기, 맥북, 졸기가 시작되면 하던 버릇과 기지개를 0.25초에 걸쳐 거둔다.
        if quirk != nil, quirkCut == nil, livePetting || working != nil || dozing { quirkCut = now }
        if stretchAt != nil, stretchCut == nil, livePetting || working != nil || keyFlies && dozing { stretchCut = now }
        let habit = poseSide < 0 ? quirkOffsets(now, t: t).mirrored : quirkOffsets(now, t: t)
        let stretch = stretchReach(now)
        // 하품은 고개를 0.4초에 들고 0.7초 머문 뒤 0.4초에 내린다. 바탕 자세와 버릇 위에 더한다.
        // 두 번째로 누른 갸웃은 0.25초에 기울이고 0.6초 머문 뒤 0.3초에 돌아온다. 그동안은 하던 고개 자세 대신 갸웃을 보인다(섞는 비율).
        // 독수리는 갸웃하지 않고 고개를 보는 사람 쪽으로 천천히 돌려 곁눈질한다(greeted).
        // 올빼미는 고개를 더 크게 눕힌다. 옆을 보던 고개는 앞으로 돌아오는 만큼만 눕힌다. 돌린 채 눕히면 턱이 가슴에 파묻힌다.
        // 쓰다듬기가 시작되면 모두 쓰다듬는 자세로 옮겨 간다.
        if working != nil, !workPosing { nodAt = -10; yawnAt = -10 }
        let yawn = -0.22 * Self.envelope(CGFloat(now - yawnAt), rise: 0.4, hold: 0.7, fall: 0.4) * (1 - pet)
        let nod = keyToddles ? 0 : nodReach(now) * (1 - pet), nodding = keyToddles && now - nodAt < 0.85, nodBefore = nodLean.now
        if keyToddles {
            nodLean.lead = Self.approach(nodLean.lead, nodding && pet == 0 ? -0.42 * poseSide * max(0, 1 - abs(headRest.y) / 0.6) : 0, dt: dt, tau: 0.07)
            nodLean.now = Self.approach(nodLean.now, nodLean.lead, dt: dt, tau: 0.06)
        }
        func nodded(_ angles: SCNVector3) -> SCNVector3 {
            if keyToddles { return SCNVector3(angles.x, angles.y, angles.z + nodLean.now) }
            return nod > 0 ? Self.mix(angles, keyStruts ? SCNVector3(-0.04, -0.45 * poseSide, 0) : SCNVector3(0, 0, -0.2 * poseSide), nod) : angles
        }
        if fresh, laptop == nil { tread = PetTread() }
        stepTread(now, dt: dt, work: working)
        let roaming = liveMood.roams && !still && !dozing
        // 바라보는 쪽과 고개의 바탕 자세. 맥북 앞에서는 화면 쪽으로 돌아 앉는다. 옆으로 많이 돌면 눈이 옆얼굴에 붙어 어색하고 맥북에 몸이 가린다.
        // 쓰다듬는 동안에도 맥북을 본 채 손을 자판에 얹고 멈춘다(FB-21). 맥북이 없으면 쓰다듬는 동안은 시선을 고르지 않는다.
        if laptop != nil {
            wantYaw = workSide * (keyStruts ? Self.treadTurn : modelYaw * Self.workTurn)
        } else if let gone = tread.gone, gone < 0.3 {
            // 맥북을 발로 밀어내는 동안은 그쪽을 그대로 본다.
            wantYaw = workSide * Self.treadTurn
        } else if roaming, !petting {
            // 스스로 볼 곳을 고른다(attention). 비가 오면 고개를 조금 든 채로 비를 구경하며 둘러본다(숙이면 시무룩해 보였다).
            // 시무룩(배고프거나 목마름): 고개를 떨구고 가끔 한숨 쉬듯 더 숙였다가 든다. 갸웃도 작다. 추우면 고개를 조금 숙여 웅크린다(x가 양수면 숙인다).
            // 고개는 시선을 바꿀 때 정한 갸웃 각도로 옮겨 가서 멈춘다. 고개를 옆으로 돌리지는 않는다(목이 몸에서 떨어져 보인다).
            let gaze = attention(now, rest: wantYaw)
            wantYaw = gaze.yaw
            let sigh = sulky ? max(0, sin(t * 0.9)) * 0.06 : 0
            let pitch = gaze.pitch * (sulky ? 0.4 : 1) + (liveMood == .rainy ? -0.08 : 0) + (liveMood == .cold ? 0.1 : 0) + (sulky ? 0.16 + sigh : 0)
            gazeRest = SCNVector3(pitch, 0, headTilt * (sulky ? 0.5 : 1))
            // 독수리가 고개를 크게 돌리는 버릇이나 곁눈질을 하는 동안은 정면까지만 돌고, 끝나면 마저 돌아앉는다. 도중에 거울상이 바뀌면 외면이 곁눈질로 바뀐다(다른 자리로 불러왔을 때).
            // 올빼미도 고개를 등 뒤까지 돌리는 버릇이 있어 같다.
            if keyStruts || keyToddles, quirk != nil || nod > 0, wantYaw * mirrorSide < 0 { wantYaw = 0 }
        }
        // 미뤄 둔 짓은 몸이 볼 쪽으로 다 돌아앉은 뒤에 시작한다. 도는 도중에 시작하면 고르던 날개가 몸 뒤쪽으로 넘어갔다.
        if let act = nextAct {
            if livePetting || working != nil || dozing { nextAct = nil } else if abs(wantYaw - yaw) < 0.12 { nextAct = nil; playQuirk(act) }
        }
        // 기뻐하면 고개를 갸웃했다가 돌아온다. 쓰다듬는 동안은 이미 기울이고 있다. 독수리는 갸웃하지 않고 외면한다(hmph). 올빼미는 퍼덕인 뒤에 제 버릇을 한다(encore).
        let cheer = keyStruts || keyToddles ? 0 : 0.22 * Self.envelope(CGFloat(now - happyAt), rise: 0.3, hold: 0.6, fall: 0.3) * (1 - pet) * poseSide
        var goal = dozing ? SCNVector3(dozeBow, 0, 0) : roaming ? gazeRest : SCNVector3Zero
        // 새는 고개를 천천히 돌리지 않고 홱 돌려 멈추며 두리번거린다. 시무룩하거나 졸 때는 다른 종족처럼 천천히 움직인다.
        let perky = keyHops && roaming && !sulky
        // 독수리는 반대로 서두르지 않는다. 턱을 든 채 천천히 고개를 돌려 한참 바라본다. 배고파도 고개를 조금만 떨군다.
        let aloof = keyStruts && roaming
        // 올빼미가 몸보다 먼저 돌린 고개(모델 기준 각도). 몸이 따라 돌면 저절로 0으로 돌아온다. 돌아앉으며 두 발을 번갈아 한 번씩 옮겨 디딘다.
        let ahead = keyToddles && laptop == nil ? max(-0.85, min(0.85, (wantYaw - yaw) * mirrorSide)) * 0.8 : 0
        let turning = CGFloat(now - shuffleAt)
        var steps: (left: CGFloat, right: CGFloat) = keyToddles ? (Self.pulse(turning - 0.12, 0.3), Self.pulse(turning - 0.42, 0.3)) : (0, 0)
        if poseSide < 0 { steps = (steps.right, steps.left) }
        if perky {
            glanceAround(now)
            goal = SCNVector3(goal.x + glance.x, glance.y, goal.z)
        } else if aloof {
            stareAround(now)
            goal = SCNVector3(goal.x + glance.x, glance.y * (sulky ? 0.7 : 1), goal.z)
        } else if keyToddles, roaming {
            if !sulky { glanceAround(now) }
            // 버릇(고개 돌리기, 갸웃)과 인사는 크게 움직이므로 바탕 고개를 정면으로 모은다. 갸웃한 채 더 기울이면 얼굴이 옆으로 다 누웠다.
            let free: CGFloat = sulky || nodding || quirk != nil && quirkCut == nil ? 0 : 1
            goal = SCNVector3(goal.x + glance.x * free, max(-1.3, min(1.3, glance.y * (1 - abs(ahead)) * free + ahead)), sulky ? goal.z : goal.z * free)
        }
        var rate: (x: CGFloat, y: CGFloat, z: CGFloat) = dozing ? (3, 8, 3) : perky ? (16, 16, 16) : aloof ? (3.5, 4.5, 3) : roaming ? (sulky ? 3 : 5, 8, 4) : (4, 8, 4)
        // 쓰다듬을 때 기대는 자세. 독수리는 손에 기대지 않고 턱을 든 채 못 이기는 척 눈만 감는다.
        let lean = keyStruts ? SCNVector3(-0.16, 0, (0.07 + sin(t * 1.5) * 0.02) * poseSide) : SCNVector3(-0.06, 0, (0.2 + sin(t * 3.2) * 0.06) * poseSide)
        if pet > 0 {
            goal = SCNVector3(goal.x + (lean.x - goal.x) * pet, goal.y * (1 - pet), goal.z + (lean.z - goal.z) * pet)
            rate = (rate.x + (8 - rate.x) * pet, 8, rate.z + (8 - rate.z) * pet)
        }
        // 맥북 앞에서는 workPose가 치기, 빨리, 생각 자세를 만들고, 쓰다듬으면 거기에 세기(pet)로 손을 자판에 얹고 고개를 기울인 자세를 섞는다(FB-21).
        // 전에는 쓰다듬는 동안 workPose를 멈췄다가 끝나는 프레임에 치던 손을 바로 넣어, 앞발이 0.13에서 0.27라디안 튀고 고개가 확 돌아왔다(EOLLA-304 측정).
        // 바탕 자세(headRest, armRest)는 보인 각도를 따라 두어 맥북을 넣으면 거기서 옮긴다.
        var workLift: CGFloat = 0
        if let working {
            if fresh || !workPosing {
                // 맥북을 막 꺼냈으면 지금 고개와 팔에서 0.3초에 걸쳐 자판으로 옮긴다.
                workShown = working
                // 올빼미가 인사하며 갸웃한 각도는 아래에서 따로 더한다.
                let from = keyToddles ? SCNVector3(headRest.x + headExtra.x, headRest.y + headExtra.y, headRest.z + headExtra.z - nodBefore) : head?.eulerAngles ?? SCNVector3Zero
                workOut = (from, armL?.eulerAngles ?? SCNVector3Zero, armR?.eulerAngles ?? SCNVector3Zero, 0)
                workSwitch = (workOut, now, 0.3)
            }
            let away = mirrors && wantYaw * mirrorSide < -0.10
            if !workPosing { workAway = away }
            workPosing = true
            let paws = keyLies || keyFlies ? (left: SCNVector3Zero, right: SCNVector3Zero) : keyUndulates ? (left: SCNVector3(Self.sealReach, Self.sealTwist, Self.sealFold), right: SCNVector3(Self.sealReach, -Self.sealTwist, -Self.sealFold)) : keySwims ? (left: SCNVector3(0, Self.flipperFold, 0), right: SCNVector3(0, -Self.flipperFold, 0)) : (left: SCNVector3(-0.7, 0, 0), right: SCNVector3(-0.7, 0, 0))
            let pose = workPose(working, t: t, now: now, typing: !livePetting, away: away, petted: (lean, paws.left, paws.right, 0), by: pet)
            workTail = Self.approach(workTail, pose.tail, dt: dt, tau: 0.06)
            workLean = Self.approach(workLean, pose.bow * (1 - pet), dt: dt, tau: 0.12)
            workLift = pose.lift
            headRest = pose.head
            // 갸웃하는 도중에 맥북을 넣어도 바탕 자세를 되찾게 더한 각도를 적어 둔다.
            let shown = nodded(headRest)
            headExtra = SCNVector3(shown.x - headRest.x, shown.y - headRest.y, shown.z - headRest.z)
            armRest = (pose.armL, pose.armR)
            if let head, !head.hasActions { Self.orient(head, to: shown) }
            if !keyFlies {
                if let armL, !armL.hasActions { Self.orient(armL, to: armRest.left) }
                if let armR, !armR.hasActions { Self.orient(armR, to: armRest.right) }
            }
        } else {
            workPosing = false
            if let head {
                if head.hasActions {
                    // 고개에 건 동작이 도는 동안은 그 각도를 바탕 자세로 삼는다.
                    headRest = SCNVector3(head.eulerAngles.x - headExtra.x, head.eulerAngles.y - headExtra.y, head.eulerAngles.z - headExtra.z)
                } else {
                    if keyToddles, pet == 0, !dozing {
                        gaze(goal, dt: dt)
                    } else {
                        headRest = Self.approach(headRest, goal, rate: rate, dt: dt)
                        gazeLead = headRest
                    }
                    let shown = nodded(SCNVector3(headRest.x + habit.head.x + yawn, headRest.y + habit.head.y, headRest.z + habit.head.z + cheer))
                    headExtra = SCNVector3(shown.x - headRest.x, shown.y - headRest.y, shown.z - headRest.z)
                    Self.orient(head, to: shown)
                }
            }
            // 팔: 맥북 앞에서 쓰다듬으면 손을 자판에 얹고, 그 밖에는 내린다. 버릇(꾹꾹이, 조르기)과 기지개는 그 위에 더한다.
            var rest = (left: SCNVector3Zero, right: SCNVector3Zero)
            if laptop != nil {
                rest = keyLies || keyFlies ? (SCNVector3Zero, SCNVector3Zero) : keyUndulates ? (SCNVector3(Self.sealReach, Self.sealTwist, Self.sealFold), SCNVector3(Self.sealReach, -Self.sealTwist, -Self.sealFold)) : keySwims ? (SCNVector3(0, Self.flipperFold, 0), SCNVector3(0, -Self.flipperFold, 0)) : (SCNVector3(-0.7, 0, 0), SCNVector3(-0.7, 0, 0))
            }
            armRest = (Self.approach(armRest.left, rest.left, rate: (14, 14, 14), dt: dt), Self.approach(armRest.right, rest.right, rate: (14, 14, 14), dt: dt))
            let lifted = 0.45 * stretch
            if !keyFlies {
                if let armL, !armL.hasActions { Self.orient(armL, to: SCNVector3(armRest.left.x + habit.armL.x, armRest.left.y + habit.armL.y, armRest.left.z + habit.armL.z - lifted)) }
                if let armR, !armR.hasActions { Self.orient(armR, to: SCNVector3(armRest.right.x + habit.armR.x, armRest.right.y + habit.armR.y, armRest.right.z + habit.armR.z + lifted)) }
            }
            workTail = Self.approach(workTail, 0, dt: dt, tau: 0.06)
            workLean = Self.approach(workLean, 0, dt: dt, tau: 0.12)
            if abs(workLean) < 0.0005 { workLean = 0 }
        }
        if keyFlies {
            // 새는 팔 대신 날개다. 기지개는 두 날개를 머리 위로 활짝 펴고, 참새와 올빼미는 자판을 빨리 쫄 때 반쯤 편 날개를 퍼덕인다. 올빼미는 날개가 커서 더 천천히 젓는다.
            workWings = Self.approach(workWings, (keyHops || keyToddles) && working == .fast ? 1 - pet : 0, dt: dt, tau: 0.1)
            if workWings < 0.002 { workWings = 0 }
            // 독수리는 맥북에 뛰어오를 때 날개를 펴고, 자판을 내리찍을 때마다 접은 날개가 조금 들썩인다.
            let beat = 0.8 * stretch + (0.35 + 0.45 * sin(t * (keyToddles ? 20 : 36))) * workWings + 0.35 * tread.wings.x + 0.2 * tread.jolt.x
            // 날개가 큰 독수리와 올빼미는 앞을 더 들어 준다. 두면 만세한 날개가 옆면만 보여 막대 같다.
            let twist = (keyStruts ? 1.1 : keyToddles ? 0.75 : 0.3) * stretch + 0.7 * workWings + 0.7 * tread.wings.x + habit.twist
            let open = max(stretch, 0.55 * workWings, 0.6 * tread.wings.x)
            poseWing(-1, open: max(open, habit.wings.left), flap: beat + habit.flaps.left, twist: twist)
            poseWing(1, open: max(open, habit.wings.right), flap: beat + habit.flaps.right, twist: twist)
        }
        // 꼬리: 쉴 때는 가만히 두고 5에서 12초마다 끝만 톡 친다. 꼬리가 옆으로 길어서 크게 흔들면 몸과 겹쳐 보인다.
        // 몸, 고개, 꼬리가 같은 박자로 계속 흔들리면 메트로놈처럼 보였다(2026-11-22 사용자 결정).
        // 새는 꼬리를 옆으로 흔들지 않고 위로 까딱인다. 참새는 더 자주 톡톡 두 번, 독수리는 드물게 한 번 천천히 까딱인다. 올빼미는 다른 종족처럼 가끔 옆으로 살랑인다.
        // 기분이 바뀌어도 치던 꼬리는 마저 치고, 새로 칠 때가 되면 미룬다. 도중에 끊거나 도중부터 시작하면 꼬리가 한 프레임에 튀었다.
        if roaming, now >= tailFlickAt + (keyStruts ? 0.8 : 0.5) { tailFlickAt = now + .random(in: keyHops ? 3...8 : keyStruts ? 8...20 : 5...12) * (sulky ? 2 : 1) }
        if !roaming, now < tailFlickAt { tailFlickAt = max(tailFlickAt, now + 1) }
        let x = CGFloat(now - tailFlickAt)
        let flick = keyStruts ? Self.pulse(x, 0.7) * 0.22 : keyHops ? (Self.pulse(x, 0.22) + Self.pulse(x - 0.24, 0.22)) * 0.38 : x > 0 && x < 0.5 ? sin(x / 0.5 * .pi * 2) * 0.12 * poseSide : 0
        if let tail, !tail.hasActions {
            let own = workTail + (keyFlies && !keyToddles ? 0 : flick) + habit.tail
            // 쓰다듬으면 꼬리를 살랑인다. 독수리는 꼬리를 흔들지 않는다.
            let wag = keyStruts ? 0 : sin(t * 10) * 0.22 * poseSide
            tail.eulerAngles.y = own + (wag - own) * pet
            // 새가 자판을 치려고 숙이면 든 꼬리가 머리 위로 올라와 깃 장식처럼 보인다. 숙인 만큼 내린다. 독수리는 꼬리가 처져 있어 조금만 내린다.
            if keyUndulates { tail.eulerAngles.x = habit.tailUp } else if keyToddles { tail.eulerAngles.x = habit.tailUp - workLean } else if keyFlies { tail.eulerAngles.x = max(flick, habit.tailUp) - workLean * (keyStruts ? 0.8 : 4) + 0.15 * tread.jolt.x }
            if tail.eulerAngles.z != habit.tailRoll { tail.eulerAngles.z = habit.tailRoll }
        }
        if keyFlies, let tail { Self.resize(tail, to: SCNVector3(1, 1, 1)) }
        // 몸 기울기와 높이. 바뀔 때만 써서 몸에 건 동작(추위 떨림)을 덮지 않는다.
        let bow = workLean + habit.bow
        // 독수리가 제자리에서 돌아설 때는 두 발을 번갈아 떼며 뒤뚱거린다. 다 돌아서면 발을 내려놓는다.
        if keyStruts {
            waddle = Self.approach(waddle, max(0, min(1, (abs(wantYaw - yaw) - 0.12) / 0.25)), dt: dt, tau: 0.12)
            if waddle < 0.004 { waddle = 0; waddlePhase = 0 } else { waddlePhase += dt * 2 * .pi * 1.5 }
        }
        let step = sin(waddlePhase) * waddle
        let tilt = SCNVector3(habit.tilt.x + bow + tread.pitch, habit.tilt.y, habit.tilt.z + (keyStruts ? sin(t * 1.5) * 0.015 : sin(t * 3.2) * 0.04) * pet * poseSide + step * 0.045 + 0.05 * (steps.right - steps.left) + tread.roll)
        if !SCNVector3EqualToVector3(tilt, tiltWritten) {
            body.eulerAngles = tilt
            tiltWritten = tilt
        }
        // 새는 다리가 있어 몸만 숙이고 낮춘다. 발은 바닥에 붙은 채 다리를 되돌리고 줄인다.
        let hip = keyFlies ? hipShift(bow) : (y: 0, z: 0)
        let height = max(1, CGFloat(basePositions["legBL"]?.y ?? 2)), dip = keyFlies ? habit.squat * height * 0.55 : 0
        let lift = workLift + habit.lift + hip.y - dip + tread.height + CGFloat(tread.shift.y)
        if lift != liftWritten {
            body.position.y = lift
            liftWritten = lift
        }
        if keyFlies {
            Self.place(body, at: SCNVector3(CGFloat(tread.shift.x), body.position.y, hip.z + CGFloat(tread.shift.z)))
            // 몸이 왼쪽으로 기울면(step이 양수) 오른발을 뗀다.
            for (name, back, tuck, side, foot) in [("legBL", habit.legs.left, habit.feet.left, CGFloat(-1), tread.feet.left), ("legBR", habit.legs.right, habit.feet.right, 1, tread.feet.right)] {
                guard let leg = parts[name], !leg.hasActions else { continue }
                let raised = max(0, step * side)
                // 자판을 밟는 발은 엉덩이 관절에서 발까지의 방향과 거리에 다리를 맞춘다(PetTread.feet). 그 밖에는 0이라 다리가 곧다.
                let down = height - CGFloat(foot.y), reach = hypot(down, CGFloat(foot.z)), long = hypot(reach, CGFloat(foot.x))
                Self.orient(leg, to: SCNVector3(back - bow - raised * 0.2 - atan2(CGFloat(foot.z), down) - tread.pitch, 0, atan2(CGFloat(foot.x), reach) - tread.roll))
                Self.resize(leg, to: SCNVector3(1, (height - dip) / height * (1 - 0.35 * tuck) * (1 - 0.24 * raised) * long / height, 1))
            }
        }
        if keyToddles {
            // 올빼미의 버릇은 고개를 들어 올리거나 옆으로 옮기기도 한다. 앞으로 내민 발(reach)은 배 앞으로 나와야 보이고, 발가락을 든 만큼 뒤꿈치가 바닥 아래로 내려가지 않게 올린다.
            func placed(_ name: String, _ back: CGFloat, _ step: CGFloat) -> SCNVector3 {
                let kick = max(0, -back)
                return SCNVector3(0, 0.6 * step + 0.9 * kick, 3.2 * abs(CGFloat(basePositions[name]?.x ?? 0)) * kick)
            }
            places = Places(head: habit.shift, left: placed("legBL", habit.legs.left, steps.left), right: placed("legBR", habit.legs.right, steps.right))
        }
        // 하던 것이 모두 끝나면 다음 버릇과 갸웃은 정한 쪽으로 한다. 꼬리를 위로 까딱이는 새는 꼬리를 기다리지 않는다. 올빼미는 돌아앉는 발도 다 디뎌야 한다.
        if quirk == nil, pet == 0, nod == 0, cheer == 0, !nodding, keyFlies && !keyToddles || flick == 0, !keyToddles || turning > 0.75 { poseSide = 1 }
        return habit.puff
    }

    // 독수리가 맥북을 밟는 동작(PetTread)을 한 프레임 나아가고, 맥북의 자리와 뚜껑과 고개가 볼 곳을 맞춘다. 몸과 다리와 날개는 sitPose가 넣는다.
    private func stepTread(_ now: CFTimeInterval, dt: CGFloat, work: PetWork?) {
        guard tread.active else { return }
        // 쓰다듬거나 고개로 인사하는 동안은 하던 발만 내려놓고 서 있는다.
        let free = !livePetting && nodReach(now) == 0, rested = tread.resting
        let strikes = tread.advance(dt, pace: !free || work == .thinking ? nil : work == .fast ? .fast : work == .typing ? .steady : nil)
        for _ in 0..<strikes { laptop?.scribble() }
        if let laptop {
            Self.place(laptop.node, at: SCNVector3(laptop.node.position.x, laptop.node.position.y, tread.place))
            // 내리찍을 때마다 뚜껑이 흔들린다.
            if !laptop.lid.hasActions { Self.orient(laptop.lid, to: SCNVector3(0, 0, PetLaptop.open - 0.16 * tread.jolt.x - 0.1 * max(0, tread.squat.x))) }
        }
        if tread.resting, !rested { treadGlance = Int.random(in: 0..<4) == 0 }
        let goal: SCNVector3
        switch work {
        case .thinking where tread.standing:
            // 생각: 화면이 아니라 먼 데를 본다. 쉴 때처럼 천천히 둘러보되 옆으로 선 만큼 고개를 보는 사람 쪽으로 둔다.
            stareAround(now)
            goal = SCNVector3(glance.x, glance.y - 0.4, 0)
        case nil:
            goal = treadGaze
        default:
            // 밟는 동안은 화면을 노려보고, 숨을 돌릴 때는 턱을 들거나 보는 사람을 곁눈질한다.
            goal = !tread.standing ? SCNVector3(0.14, -0.1, 0) : !tread.resting ? SCNVector3(0.09, -0.12, 0) : treadGlance ? SCNVector3(-0.02, -0.6, 0) : SCNVector3(-0.08, -0.15, 0)
        }
        treadGaze = Self.approach(treadGaze, goal, rate: (5, 5, 5), dt: dt)
    }

    // 쉬는 몸의 숨쉬기, 웅크림, 기지개, 폴짝, 털 부풀리기를 숨쉬기 노드(bounce)에 준다.
    // 숨은 박자(breathPhase)를 끊지 않고 이어 가며 깊이와 빠르기, 웅크림만 목표로 옮긴다. 기분이 바뀌거나 쓰다듬기가 시작하고 끝나도,
    // 걷다 앉거나 먹이를 받아도 숨이 처음부터 다시 시작하지 않는다. 걷거나 들린 동안은 숨을 거두고 앉으면 다시 쉰다.
    private func stepRest(_ now: CFTimeInterval, dt: CGFloat, puff: CGFloat) {
        let sitting = !keyIsWalk && liveMood != .held
        let breathing = sitting && key != "egg"
        let deep = keyIsSleep || liveMood == .asleep
        // 숨의 깊이(몸 크기 비율)와 반 번 쉬는 시간(초). 더우면 빠르고 얕게 헐떡이고, 푹 잘 때는 느리고 깊다.
        let depthGoal: CGFloat = !breathing ? 0 : liveMood == .warm ? 0.025 : deep ? 0.02 : 0.012
        let paceGoal: CGFloat = liveMood == .warm ? 0.5 : deep ? 2.6 : 1.8
        breathDepth = Self.approach(breathDepth, depthGoal, dt: dt, tau: depthGoal > breathDepth ? 0.6 : 0.2)
        if abs(breathDepth - depthGoal) < 0.00005 { breathDepth = depthGoal }
        breathPace = Self.approach(breathPace, paceGoal, dt: dt, tau: 0.8)
        breathPhase = (breathPhase + dt * .pi / breathPace).truncatingRemainder(dividingBy: 2 * .pi)
        let breath = (1 - cos(breathPhase)) / 2 * breathDepth
        // 웅크림: 졸 때 0.92, 추울 때 0.96. 먹이를 받을 때 졸거나 자던 중이면 깨기 전까지 웅크린다(mealCrouch).
        // 전에는 기분이 바뀌는 프레임에 몸 높이가 8% 툭 줄거나 펴졌다.
        // 새는 추우면 웅크리지 않고 깃털을 부풀려 동글동글해진다.
        // 갈매기는 웅크림, 부풀리기, 기지개를 모두 자세(PetGull)로 그리므로 몸 크기는 숨만큼만 바뀐다.
        let crouchGoal: CGFloat = !breathing || gull != nil ? 1 : mealID != nil ? (mealCrouch ? 0.92 : 1) : liveMood == .sleepy && !keyIsSleep ? 0.92 : liveMood == .cold && !keyFlies ? 0.96 : 1
        let puff = breathing && keyFlies && gull == nil && liveMood == .cold && mealID == nil ? puff * (keyStruts ? 1.06 : 1.1) : puff
        crouch = Self.approach(crouch, crouchGoal, dt: dt, tau: 0.15)
        if abs(crouch - crouchGoal) < 0.0005 { crouch = crouchGoal }
        puffed = Self.approach(puffed, puff, dt: dt, tau: 0.08)
        if abs(puffed - puff) < 0.0005 { puffed = puff }
        sagged = Self.approach(sagged, habitSag, dt: dt, tau: 0.05)
        if abs(sagged - habitSag) < 0.0005 { sagged = habitSag }
        slimmed = Self.approach(slimmed, habitSlim, dt: dt, tau: 0.05)
        if abs(slimmed - habitSlim) < 0.0005 { slimmed = habitSlim }
        stepSnow(now, sitting: breathing)
        let stretch = gull == nil ? stretchReach(now) : 0
        if let at = stretchAt, now - at > 1.3 || stretchCut.map({ now - $0 > 0.3 }) == true {
            stretchAt = nil
            stretchCut = nil
        }
        let hop = sitting ? hopShape(now) : (height: 0, squash: 1)
        // 세로로 늘면 가로와 앞뒤는 조금 줄고, 눌리면 넓어진다. 숨은 위로 더 크게 쉰다. 놀란 올빼미는 위로 길쭉하고 홀쭉해진다.
        let y = crouch * (1 + breath) * (1 + 0.06 * stretch) * hop.squash * puffed * (1 - sagged) * (1 + 0.14 * slimmed)
        let xz = (1 + breath * 0.6) * (1 - 0.015 * stretch) * (1 + (1 - hop.squash) * 0.5) * puffed * (1 + sagged * 0.5) * (1 - 0.13 * slimmed)
        Self.resize(bounce, to: SCNVector3(xz, y, xz))
        Self.place(bounce, at: SCNVector3(0, hop.height + shuffle, 0))
    }

    // 눈 오는 날의 폴짝. 눈이 오기 시작하면 신나서 두 번 뛰고(animate), 그 뒤로는 4에서 24초마다 한 번 뛴다.
    // 걷거나 쓰다듬거나 다른 동작을 하는 동안 때가 되면 조금 미뤘다가 뛴다.
    private func stepSnow(_ now: CFTimeInterval, sitting: Bool) {
        guard liveMood == .snowy else {
            // 들었다 놓는 동안은 눈이 계속 오므로 순서를 버리지 않는다.
            if liveMood != .held, !snowHops.isEmpty { snowHops = [] }
            return
        }
        guard let next = snowHops.first, now >= next else { return }
        let landed = now - hopAt > (hopBig ? 0.75 : 0.4)
        let free = sitting && !keyIsSleep && mealID == nil && !livePetting && laptop == nil && quirk == nil
            && plop == nil && morphTracks.isEmpty && stretchAt == nil && landed && !aloft
        guard free else {
            snowHops[0] = now + 1.5
            return
        }
        snowHops.removeFirst()
        if keySwaggers, Bool.random() {
            // 갈매기는 날개에 앉은 눈을 푸르르 턴다.
            playQuirk("shake")
        } else if keyHops || keySwaggers || keyToddles {
            startFlutter(small: true)
        } else if keyStruts {
            // 독수리는 눈이 와도 뛰지 않는다. 쌓인 눈을 부르르 턴다.
            playQuirk("rouse")
        } else {
            hopAt = now
            hopBig = false
        }
        boost(0.5)
        if snowHops.isEmpty { snowHops = [now + .random(in: 4...24)] }
    }

    // 폴짝의 높이(칸)와 세로 눌림(1이 그대로). 기뻐할 때는 0.1초 웅크렸다가 1.5칸 뛰어 착지에서 눌렸다 펴진다(0.68초).
    // 눈 올 때는 1칸만 가볍게 뛴다(0.32초). 전에는 몸에 동작으로 걸어 숨쉬기와 같은 몸 크기를 서로 덮어썼다.
    private func hopShape(_ now: CFTimeInterval) -> (height: CGFloat, squash: CGFloat) {
        let x = CGFloat(now - hopAt)
        guard x > 0 else { return (0, 1) }
        if !hopBig {
            guard x < 0.32 else { return (0, 1) }
            let u = x / 0.32
            return (4 * u * (1 - u), 1)
        }
        let s = Self.smoothstep
        switch x {
        case ..<0.1:
            return (0, 1 - 0.12 * s(x / 0.1))
        case ..<0.3:
            let u = (x - 0.1) / 0.2
            return (1.5 * (1 - (1 - u) * (1 - u)), 0.88 + 0.18 * s((x - 0.1) / 0.12))
        case ..<0.48:
            let u = (x - 0.3) / 0.18
            return (1.5 * (1 - u * u), 1.06 - 0.06 * s(u))
        case ..<0.54:
            return (0, 1 - 0.1 * s((x - 0.48) / 0.06))
        case ..<0.68:
            return (0, 0.9 + 0.1 * s((x - 0.54) / 0.14))
        default:
            return (0, 1)
        }
    }

    // 웅크리고 자는 고양이와 강아지의 고개 각도. 잠 모델은 이 각도에서 볼이 바닥에 닿게 만든다(scripts/models/poses.mjs의 SLEEP_TILT, SLEEP_PITCH).
    private static let curlTilt = SCNVector3(0.13, 0, 0.28)

    private func animate(_ mood: PetMood, reduced: Bool) {
        // 앉은 몸은 프레임 구동(sitPose)이 고개, 팔, 꼬리를 지금 자세에서 새 자세로 옮긴다(posed, EOLLA-304).
        // 그 밖(잠 모델 등)은 고개와 팔을 새 자세로 바로 넣지 않고 지금 각도에서 0.3초에 걸쳐 옮긴다. 졸다 깰 때 고개가 한 프레임에 툭 섰다.
        // 새는 뛰는 동안에도 프레임 구동이 고개까지 맡는다. 갈매기는 자는 동안에도 PetGull이 온몸의 자세를 만든다.
        let posed = !reduced && key != "egg" && (gull != nil || (!keyIsWalk || keyFlies) && !keyIsSleep)
        let before = reduced || posed ? [:] : ["head", "armL", "armR"].reduce(into: [String: SCNVector3]()) { $0[$1] = parts[$1]?.eulerAngles }
        resetPose()
        defer { settle(from: before) }
        // 졸 때는 고개를 떨구고 몸을 조금 웅크린다. 프레임 구동에서는 sitPose와 stepRest가 천천히 옮긴다.
        // 움직임 줄이기에서는 숨쉬기 노드(bounce)가 움직이지 않으므로 몸에 바로 준다.
        if mood == .sleepy, !posed { parts["head"]?.eulerAngles.x = dozeBow }
        if mood == .sleepy, reduced, gull == nil { body.scale.y = 0.92 }
        // 졸거나 잘 때는 눈을 감고, 깨어 있을 때는 몇 초마다 깜빡인다(눈꺼풀이 0.12초 덮였다 사라진다).
        let resting = mood == .sleepy || mood == .asleep
        // 푹 잘 때는 고개를 옆으로 조금 눕힌다. 똑바로 앞을 보면 자는 얼굴이 아니라 앉은 얼굴처럼 보였다(2026-11-22, 디자인 점검).
        // 옆으로 웅크린 고양이와 강아지는 볼이 바닥에 닿게 더 눕히고 숙인다(curlTilt, EOLLA-262).
        // 독수리는 잘 때도 고개를 거의 기울이지 않는다. 많이 눕히면 갸웃하는 것처럼 귀여워졌다.
        // 엎드려 턱을 바닥에 괴고 자는 아기와 꼬마 올빼미도 조금만 눕힌다. 머리가 넓어 더 눕히면 한쪽 뺨이 바닥 아래로 내려갔다.
        if mood == .asleep, keyIsSleep, gull == nil {
            let curled = key.hasPrefix("cat-") || key.hasPrefix("dog-")
            parts["head"]?.eulerAngles = curled ? Self.curlTilt : SCNVector3(0, 0, keyStruts ? 0.06 : keyToddles && Self.model(key)?.stage != "grown" ? 0.08 : 0.22)
        }
        // 프레임 구동에서는 stepLids가 정한다.
        if driving { stepLids(CACurrentMediaTime()) } else { parts["eyesClosed"]?.isHidden = !resting }
        // 들렸을 때의 흔들림과 버둥거림은 프레임 구동(tick)이 그린다.
        if mood == .held, !keyFlies { parts["armL"]?.eulerAngles.z = -0.8; parts["armR"]?.eulerAngles.z = 0.8 }
        // 바깥 날씨: 비와 눈은 펫 둘레에 내리고(알도), 비가 오면 고개를 살짝 들어 비를 구경한다. 움직임 줄이기에서는 효과를 띄우지 않는다.
        // 예전에는 고개를 숙였는데 시무룩해 보인다는 사용자 의견으로 바꿨다(2026-11-14). 프레임 구동에서는 sitPose가 시선에 더한다.
        if mood == .rainy, !posed { parts["head"]?.eulerAngles.x = -0.08 }
        // 움직임 줄이기에서 같이 일할 때는 맥북을 보며 손을 키보드에 올린 채 멈춰 있다.
        if reduced, liveWork != nil {
            parts["head"]?.eulerAngles.x = 0.08
            if keyStruts { standOnLaptop() } else if gull == nil { parts["armL"]?.eulerAngles.z = -0.2; parts["armR"]?.eulerAngles.z = 0.2 }
        }
        guard !reduced else { return }
        if mood == .happy {
            // 웅크렸다가 늘어나며 폴짝 뛰고, 착지에서 눌렸다 펴진다(2026-11-22 사용자 결정). 두 번 같은 높이로 뛰던 것은 기계처럼 보였다.
            // 막 내려놓은 직후에는 폴짝 뛰지 않는다. 내려앉으며 눌렸다 펴지는 움직임과 겹치면 덜컥거려 보인다.
            // 폴짝은 숨쉬기 노드(bounce)에서 stepRest가 그리고, 고개 갸웃은 sitPose가 그린다. 걷는 동안에는 뛰지 않는다.
            let now = CACurrentMediaTime()
            if now - releasedAt > 0.6, !keyIsWalk {
                if keySwaggers, Int.random(in: 0..<3) == 0 {
                    // 갈매기는 세 번에 두 번 떠올라 바람을 타고, 한 번은 하늘을 보며 끼룩끼룩 길게 외친다.
                    playQuirk("longcall")
                } else if keyHops || keySwaggers || keyToddles {
                    // 참새와 갈매기와 올빼미는 폴짝 뛰는 대신 제자리에서 퍼덕이며 떠오른다. 올빼미는 내려앉자마자 이어서 울거나 고개를 돌린다(encore).
                    // 올빼미는 날갯짓이 느긋해 다 내려앉으면 기쁨(2초)이 거의 끝난다. 아래처럼 기다리는 동작으로 걸면 그사이 지워졌다.
                    startFlutter()
                    if keyToddles, flutter != nil { encore = Int.random(in: 0..<3) > 0 ? "hoot" : Self.model(key)?.quirk }
                } else if !keyStruts {
                    hopAt = now
                    hopBig = true
                }
                boost(0.9)
            }
            happyAt = now
            // 반가울 때 폴짝 뛴 뒤 품종 버릇을 한 번 보여 준다.
            // 참새는 퍼덕이고 내려앉은 뒤 짹짹거린다. 세 번에 한 번은 깃털을 부풀려 턴다.
            // 독수리는 반가워도 뛰지 않는다. 누르자마자 두 날개를 활짝 펴 보인다. 세 번에 한 번은 흥 하고 고개를 돌렸다가 곁눈질한다.
            // 갈매기는 떠 있는 동안 외치므로 더 하지 않는다.
            if Self.model(key)?.quirk != nil, !keySwaggers, encore == nil {
                let song = keyHops && Int.random(in: 0..<3) > 0 ? "chirp" : keyStruts && Int.random(in: 0..<3) > 0 ? "unfurl" : nil
                body.runAction(.sequence([.wait(duration: keyStruts ? 0.1 : keyHops ? 1.5 : 0.8), .run { [weak self] _ in DispatchQueue.main.async { self?.playQuirk(song) } }]), forKey: "habit")
            }
        } else if keyIsWalk, mood != .held {
            // 걸음은 프레임 구동(tick)이 그린다. 먹이를 향해 걸을 때도 같다.
        } else if key != "egg", mood != .held {
            // 숨쉬기와 웅크림(졸 때, 추울 때)은 stepRest가 기분에 맞춰 이어서 옮긴다.
            if mood == .snowy, snowHops.isEmpty {
                // 눈: 처음에 신나서 두 번 폴짝 뛰고, 그 뒤로는 4에서 24초마다 한 번만 뛴다(stepSnow).
                // 3초마다 계속 뛰면 하루 종일 움직여 거슬렸다(2026-11-22 사용자 결정). 걷고 앉을 때마다 다시 두 번 뛰지는 않는다.
                // 독수리는 뛰지 않고 눈을 턴다(stepSnow). 처음에도 한 번이면 된다.
                let now = CACurrentMediaTime()
                snowHops = keyStruts ? [now + 0.8] : [now + 0.6, now + 1.17]
            }
            if mood == .cold {
                // 추움: 추워지는 순간 한 번 크게 부르르 떨고, 그 뒤로는 웅크린 채 1에서 2분에 한 번만 작게 떤다. 숙인 고개는 tick이 그린다.
                // 몇 초마다 계속 떨면 화면 구석에서 하루 종일 움직여 거슬렸다(2026-11-19 사용자 결정).
                // 걷고 앉을 때마다 animate가 다시 도므로, 큰 떨림은 10분에 한 번만 하고 작은 떨림 때는 따로 기억한다.
                let now = CACurrentMediaTime()
                if now - bigShiverAt > 600 {
                    bigShiverAt = now
                    shiverAt = now + .random(in: 30...150)
                    // 떨림은 0.05초마다 방향을 바꾸므로 30장이면 박자가 어긋나 들쭉날쭉 흔들린다. 떠는 동안 boost로 올린다(EOLLA-207).
                    boost(1.5)
                    shiverNode.runAction(.sequence([.wait(duration: 0.3), shiver(0.05, 10)]), forKey: "bigShiver")
                }
                scheduleShiver()
            }
            // 쓰다듬는 동안에도 때를 센다. 그동안 때가 되면 그 동작은 건너뛴다(idleMoments).
            if mood.roams, liveWork == nil { idleMoments() }
            // 쉴 때 스스로 하는 시선과 고개 및 꼬리의 흔들림은 프레임 구동(sitPose)이 그린다.
        }
    }

    private func settle(from before: [String: SCNVector3]) {
        guard liveWork == nil else { return }
        for (name, old) in before {
            guard let node = parts[name], !node.hasActions else { continue }
            let target = node.eulerAngles
            guard abs(target.x - old.x) + abs(target.y - old.y) + abs(target.z - old.z) > 0.02 else { continue }
            node.eulerAngles = old
            let move = SCNAction.rotateTo(x: target.x, y: target.y, z: target.z, duration: 0.3)
            move.timingMode = .easeInEaseOut
            node.runAction(move, forKey: "settle")
            boost(0.4)
        }
    }

    // 모든 동작을 멈추고 부위를 기본 자세로 돌린다. 눈은 뜬 상태다.
    // 프레임 구동으로 앉은 몸(먹이 연출 밖)은 고개, 팔, 꼬리, 몸 기울기와 높이를 sitPose가 지금 자세에서 이어서 옮기므로 0으로 되돌리지 않는다(soft).
    // 전에는 기분이 바뀌거나 쓰다듬기가 시작하고 끝날 때마다 하던 자세가 한 프레임에 0으로 돌아갔다(EOLLA-304).
    private func resetPose() {
        tuckApplied = 0
        if gull != nil {
            // 갈매기의 자세는 PetGull이 지금 자세에서 이어 가므로 걸어 둔 동작(떨림, 이어서 할 일)만 지운다.
            body.removeAllActions()
            bounce.removeAllActions()
            body.scale = SCNVector3(1, 1, 1)
            for node in parts.values { node.removeAllActions() }
            glow.light?.removeAllAnimations()
            effects.stopTwinkle()
            if !driving { parts["eyesClosed"]?.isHidden = true }
            return
        }
        // 새는 뛰거나 나는 동안에도 자세를 0으로 되돌리지 않는다. 되돌리면 숙인 몸이 한 프레임에 벌떡 섰다. 앉은 몸과 뛰는 몸이 같아 이어서 옮긴다(carryPose).
        // 먹이로 뛰어가기 시작할 때(mealWalking)도 같다. 음식을 보려고 돌린 고개가 한 프레임에 앞을 봤다.
        let soft = driving && key != "egg" && (!keyIsWalk || keyFlies) && !keyIsSleep && (mealID == nil || keyFlies && mealWalking)
        body.removeAllActions()
        // 새가 떨던 동작도 지우고(shiverNode) 떨다 만 기울기는 짧게 세운다.
        bounce.removeAllActions()
        if bounce.eulerAngles.z != 0 { bounce.runAction(.rotateTo(x: 0, y: 0, z: 0, duration: 0.05)) }
        if !soft {
            // 폴짝(moveBy)은 몸을 상대 위치로 올렸다 내리므로, 도중에 동작을 지우면 올라간 높이가 그대로 남는다(EOLLA-261). 앉은 몸의 높이는 늘 0이다.
            body.position.y = 0
            // 콩콩 뛰는 새는 발을 붙인 동안 몸을 앞뒤로도 옮긴다(tick).
            body.position.z = 0
            body.eulerAngles = SCNVector3Zero
        }
        // 배가 볼록하던 도중에 끊기면(먹이 연출) 부푼 몸이 한 프레임에 줄었다. 부푼 만큼은 숨쉬기 노드가 이어받아 줄인다(puffed).
        if driving { puffed *= CGFloat(body.scale.y) }
        body.scale = SCNVector3(1, 1, 1)
        body.removeAllAnimations()
        // 등 위 친구(buddy)는 자세와 상관없이 제 길을 가므로 되돌리지 않는다. 되돌리면 첫 자리로 한 프레임 튀었다.
        for (name, node) in parts where name != "buddy" {
            node.removeAllActions()
            node.removeAllAnimations()
            // 새의 날개는 layWings가 매 프레임 넣고, 굽힌 다리와 펼친 꼬리의 크기도 프레임 구동이 정한다. 되돌리면 다음 프레임까지 날개가 접혀 깜빡였다.
            if keyFlies, driving, Self.featherParts.contains(name) { continue }
            if !soft { node.eulerAngles = SCNVector3Zero }
            if !(keyFlies && soft) { node.scale = SCNVector3(1, 1, 1) }
            // 새의 고개 자리(neckOut)와 올빼미가 옮긴 고개와 두 발(places)도 프레임 구동이 정한다.
            if let base = basePositions[name], !(keyFlies && soft && name == "head"), !(keyToddles && driving && ["head", "legBL", "legBR"].contains(name)) { node.position = base }
        }
        glow.light?.removeAllAnimations()
        effects.stopTwinkle()
        // 부위를 모두 1배로 돌렸으므로 목도리는 지금 펼친 만큼으로 다시 맞춘다. 펼치고 접는 것은 stepFrill이 이어 간다.
        if let frill = parts["frill"] {
            frill.scale = frillScale
            frill.eulerAngles.x = -0.35
        }
        if !driving { parts["eyesClosed"]?.isHidden = true }
        // 혀를 날름하던 도중에 동작을 지우면 혀가 나온 채 남았다.
        parts["tongue"]?.isHidden = true
    }

    // 목도리 크기: 접으면 0.85배, 활짝 펴면 1.15배다. 두께(z)는 접었을 때 그대로 두고 펼칠 때만 같이 커진다.
    private var frillScale: SCNVector3 {
        let open = Self.smoothstep(frillRamp)
        return SCNVector3(0.85 + 0.3 * open, 0.85 + 0.3 * open, 1 + 0.15 * open)
    }

    // 목도리를 펼친 정도를 지금 값에서 이어 옮긴다. 기쁨이 도중에 끝나거나 자세 모델이 바뀌어도 그 자리에서 접는다.
    // 전에는 펼치기(기분 동작)와 접기(resetPose)를 목도리에 따로 걸어 같은 크기를 서로 덮어썼다. 놓은 뒤와 걷다 누른 뒤에
    // 접기가 늦게 끝나며 활짝 편 목도리가 한 프레임에 접힌 크기로 줄었다(EOLLA-357).
    private func stepFrill(_ now: CFTimeInterval, dt: CGFloat) {
        guard let frill = parts["frill"] else { return }
        let open = liveMood == .happy && now - happyAt < 1
        frillRamp = open ? min(1, frillRamp + dt / 0.2) : max(0, frillRamp - dt / 0.4)
        // 기쁨이 끝나 쉬는 박자(초당 30장)로 돌아간 뒤에 접을 때도 부드럽게 그린다.
        if !open, frillRamp > 0 { boost(0.1) }
        Self.resize(frill, to: frillScale)
    }

    // resetPose처럼 기본 자세로 돌리되 다리, 꼬리, 몸은 지금 자세에서 seconds에 걸쳐 내려놓는다.
    // 걷다 멈춘 다리를 resetPose로 돌리면 걸음 도중의 각도에서 한 프레임에 툭 펴졌다(2026-12-09 측정).
    private func restPose(over seconds: TimeInterval) {
        guard gull == nil else { resetPose(); return }
        // 고개와 팔도 같이 내린다. 버릇이나 쓰다듬기 도중에 먹이를 받으면 전에는 한 프레임에 0으로 돌아갔다(EOLLA-304).
        // 새의 날개는 carryPose가 거둔다.
        let names = ["legFL", "legFR", "legBL", "legBR", "tail", "head"] + (keyFlies ? [] : ["armL", "armR"])
        untuckTail()
        defer { tuckTail() }
        let angles = names.reduce(into: [String: SCNVector3]()) { $0[$1] = parts[$1]?.eulerAngles }
        let lifted = body.position.y, slid = body.position.z, tilted = body.eulerAngles
        // 돌아앉느라 꼬리를 넘기던 중이면 넘긴 만큼은 빼고 내린 뒤 다시 얹는다. 전에는 넘긴 각도에 한 번 더 더해져
        // 돌아앉다가 먹이를 받으면 꼬리가 한 프레임에 2라디안까지 튀었다(EOLLA-367).
        // 자판을 밟던 독수리는 몸을 옆으로도 옮겨 두고 있다. 새는 모든 모델의 가운데가 0이다. 굽힌 다리와 고개 자리는 carryPose가 되돌린다.
        let aside = keyFlies ? body.position.x : 0
        resetPose()
        func eased(_ action: SCNAction) -> SCNAction {
            action.timingMode = .easeInEaseOut
            return action
        }
        for (name, old) in angles {
            guard let node = parts[name], abs(old.x) + abs(old.y) + abs(old.z) > 0.002 else { continue }
            node.eulerAngles = old
            // 등 뒤까지 돌린 올빼미의 고개는 각도마다 따로 옮기면 한 바퀴 구른다. 가까운 쪽으로 돌려 놓는다.
            node.runAction(eased(.rotateTo(x: 0, y: 0, z: 0, duration: seconds, usesShortestUnitArc: keyToddles && name == "head")), forKey: "rest")
        }
        var settle: [SCNAction] = []
        if abs(lifted) > 0.001 || abs(slid) > 0.001 || abs(aside) > 0.001 {
            body.position.y = lifted
            body.position.z = slid
            settle.append(eased(.moveBy(x: -aside, y: -lifted, z: -slid, duration: seconds)))
        }
        if abs(tilted.x) + abs(tilted.y) + abs(tilted.z) > 0.002 {
            body.eulerAngles = tilted
            // 제자리 한 바퀴(버릇 spin) 도중이면 가까운 쪽으로 돌려 놓는다.
            settle.append(eased(.rotateTo(x: 0, y: 0, z: 0, duration: seconds, usesShortestUnitArc: true)))
        }
        if !settle.isEmpty { body.runAction(.group(settle), forKey: "rest") }
        boost(seconds + 0.1)
    }

    // 쉬는 동안의 작은 동작 둘(하품, 기지개). 바탕화면에서는 40에서 90초마다 하나씩, 같은 동작이 이어지지 않는 순서로 돈다.
    // 말풍선 없이 동작만으로 살아 있음을 보인다. 부위 이름(머리, 몸, 팔, 혀, 눈꺼풀)만 쓰므로 모든 종족이 같이 쓴다.
    // 품종 버릇 동작(docs/eolla-rules.md 7절). 앉은 모델에서만 하고, 움직임 줄이기에서는 하지 않는다.
    // 무료 고양이는 꾹꾹이, 무료 강아지는 꼬리 흔들기, 유료 품종은 품종마다 다르다. 이름은 모델 JSON의 quirk.
    // 마지막 세 줄은 새가 쉬는 동안 하는 짓이다(birdMoment). 첫 줄은 참새, 둘째 줄은 독수리, 셋째 줄은 올빼미다. 갈매기의 것은 PetGull.lengths에 있다.
    static let quirkLength: [String: CFTimeInterval] = [
        "knead": 2.6, "wag": 2.0, "slowblink": 2.2, "puff": 1.8, "sweep": 2.4,
        "flop": 2.8, "bounce": 1.3, "wiggle": 1.6, "beg": 2.2, "spin": 1.1, "bubble": 2.0, "wave": 2.4, "banana": 2.6, "proud": 2.4,
        "rustle": 1.8, "fish": 2.4,
        "peck": 2.4, "preen": 3.0, "flick": 0.9, "chirp": 1.8, "reach": 2.4, "bathe": 2.6, "quiver": 2.2,
        "hmph": 2.9, "gaze": 4.2, "groom": 3.6, "talon": 2.6, "unfurl": 3.2, "rouse": 2.1,
        "swivel": 3.1, "tilt": 3.0, "bob": 2.8, "hoot": 3.0, "slim": 2.7, "nod": 3.8,
    ].merging(PetGull.lengths) { own, _ in own }

    // name을 주지 않으면 이 품종의 버릇을 한다.
    func playQuirk(_ name: String? = nil) {
        guard previousReduced != true, let name = name ?? Self.model(key)?.quirk, !aloft, !keyIsWalk, !keyIsSleep, mealID == nil, !livePetting, liveWork == nil else { return }
        // 하던 버릇이 아직 끝나지 않았으면 처음부터 다시 하지 않는다. 다시 시작하면 하던 자세가 한 프레임에 0으로 돌아갔다.
        if quirk != nil, quirkCut == nil { return }
        endQuirk()
        quirk = name
        quirkStart = CACurrentMediaTime()
        quirkBeat = 0
        refreshFrameRate()
        // 바다거북의 버릇: 머리 위로 작은 물방울 거품이 보글보글 올라간다.
        // 바다거북과 물범은 버릇을 할 때 거품이 올라온다(사용자 결정, 2026-12-16).
        if ["bubble", "wave", "banana", "proud", "fish"].contains(name) { bubbles() }
    }

    private func bubbles() {
        let bounds = worldBounds(excludingTail: true)
        let head = parts["head"].map { $0.convertPosition(SCNVector3Zero, to: sway) }
        let x = head?.x ?? (bounds.minX + bounds.maxX) / 2
        let size = min(1.6, max(0.9, (bounds.maxY - bounds.minY) / 9))
        effects.bubbles(at: SCNVector3(x, bounds.maxY - 0.5, bounds.maxZ + 1), size: size)
    }

    // 새가 짹짹거릴 때 부리 앞에서 음표 하나가 바라보는 쪽 위로 떠오른다.
    private func singNote(fan: CGFloat = 0) {
        guard let head = parts["head"], let box = head.geometry?.boundingBox else { return }
        let beak = head.convertPosition(SCNVector3(0, box.min.y + (box.max.y - box.min.y) * 0.35, box.max.z), to: sway)
        let middle = head.convertPosition(SCNVector3(0, 0, (box.min.z + box.max.z) / 2), to: sway)
        // 얼굴을 가리지 않게 부리에서 바깥으로 조금 떨어진 곳에서 나온다. 갈매기는 앞을 보고도 외치므로 머리의 옆 끝보다도 바깥에서 나온다. 올빼미는 얼굴판이 넓어 얼굴 옆까지 뗀다.
        let side: CGFloat = beak.x < middle.x ? -1 : 1, size = 0.75 + 0.25 * headHeight
        var out = beak.x + side * (keyToddles ? (box.max.x - box.min.x) / 2 - 0.4 : 2.6 * size)
        if gull != nil {
            let edges = [(box.min.x, box.min.z), (box.min.x, box.max.z), (box.max.x, box.min.z), (box.max.x, box.max.z)].map { head.convertPosition(SCNVector3($0.0, 0, $0.1), to: sway).x * side }
            out = side * max(out * side, (edges.max() ?? 0) + 1.4 * size)
        }
        let point = SCNVector3(out, beak.y + 1.2 * size, beak.z + 2)
        var room = CGFloat.infinity
        if gull != nil, let lens = camera.camera {
            // 음표가 창 밖으로 잘리지 않게 창 끝까지만 떠간다. 먹이 앞에 선 갈매기는 창 가장자리 가까이에서 외친다.
            let aspect = view.map { $0.bounds.width / max(1, $0.bounds.height) } ?? 1.2
            room = max(0, lens.orthographicScale * aspect - 1.6 * size - side * (sway.convertPosition(point, to: nil).x - camera.position.x))
        }
        effects.note(at: point, side: side, size: size, fan: fan, room: room)
    }

    // 품종 버릇이 이번 프레임에 앉은 자세에 더하는 것(sitPose). 세기(ease)와 끊긴 뒤 빠지는 정도(fade)를 이미 곱했다.
    // 전에는 고개, 팔, 몸을 직접 덮어써서 쓰다듬기가 시작하는 순간 버릇이 한 프레임에 끝나고 자세가 0으로 튀었다(EOLLA-304).
    private struct Habit {
        var head = SCNVector3Zero
        var armL = SCNVector3Zero
        var armR = SCNVector3Zero
        // 새의 날개를 편 정도와 위로 드는 각도(왼쪽, 오른쪽).
        var wings: (left: CGFloat, right: CGFloat) = (0, 0)
        var flaps: (left: CGFloat, right: CGFloat) = (0, 0)
        // 날개 앞을 드는 각도. 앞에서도 날개 면이 보이게 한다. 두면 얇은 옆면만 보여 막대처럼 보인다.
        var twist: CGFloat = 0
        // 새가 발을 바닥에 붙인 채 몸을 숙이는 각도(bow), 다리를 굽혀 몸을 낮추는 정도(squat, 0에서 1), 다리를 뒤로 뻗는 각도(legs).
        // 다리를 접어 발을 드는 정도(feet, 0에서 1)는 독수리만 쓴다.
        var bow: CGFloat = 0
        var squat: CGFloat = 0
        var legs: (left: CGFloat, right: CGFloat) = (0, 0)
        var feet: (left: CGFloat, right: CGFloat) = (0, 0)
        var tail: CGFloat = 0
        // 꼬리를 위아래로 드는 각도. 물범(바나나 자세)과 새만 쓴다.
        var tailUp: CGFloat = 0
        // 몸이 옆으로 기울 때 꼬리를 바닥에 붙여 두려고 되돌리는 각도(랙돌 늘어지기).
        var tailRoll: CGFloat = 0
        var tilt = SCNVector3Zero
        var lift: CGFloat = 0
        var puff: CGFloat = 1
        // 고개를 제자리에서 옮기는 거리(칸). 올빼미만 쓴다.
        var shift = SCNVector3Zero

        // 좌우를 바꾼 버릇(poseSide).
        var mirrored: Habit {
            var other = self
            other.head = PetSceneController.mirrored(head)
            other.armL = PetSceneController.mirrored(armR)
            other.armR = PetSceneController.mirrored(armL)
            other.wings = (wings.right, wings.left)
            other.flaps = (flaps.right, flaps.left)
            other.legs = (legs.right, legs.left)
            other.feet = (feet.right, feet.left)
            other.tail = -tail
            other.tailRoll = -tailRoll
            other.tilt = PetSceneController.mirrored(tilt)
            other.shift.x = -shift.x
            return other
        }
    }

    private func quirkOffsets(_ now: CFTimeInterval, t: CGFloat) -> Habit {
        var habit = Habit()
        habitShut = false
        habitSag = 0
        habitSlim = 0
        guard let name = quirk else { return habit }
        guard let length = Self.quirkLength[name] else { endQuirk(); return habit }
        let p = CGFloat((now - quirkStart) / length)
        // 끊기면(quirkCut) 0.25초에 걸쳐 거둔다. 제자리 한 바퀴(spin)는 끝까지 돈다. 도중에 거두면 거꾸로 휙 돌았다.
        let fade = name == "spin" ? 1 : quirkCut.map { 1 - Self.smoothstep(CGFloat(now - $0) / 0.25) } ?? 1
        guard p < 1, fade > 0 else { endQuirk(); return habit }
        // 시작과 끝을 부드럽게 잇는 세기(0에서 1로 갔다가 0으로). 처음과 끝의 12%는 빠르기까지 0에서 붙고 0으로 잦아든다.
        // sin만 쓰면 세기가 0에서 곧게 붙고 곧게 끝나, 빠르게 흔드는 버릇(씰룩, 꼬리 흔들기)이 시작하고 끝나는 프레임에 툭 움직였다(EOLLA-304 측정).
        let ease = sin(min(1, p) * .pi) * Self.smoothstep(min(p, 1 - p) / 0.12) * fade
        let clock = CGFloat(now - quirkStart)
        // 끊긴 뒤에는 눈을 감기지 않는다. 쓰다듬기와 졸기는 stepLids가 따로 감긴다.
        let whole = quirkCut == nil
        switch name {
        case "knead":
            // 꾹꾹이: 앞발을 번갈아 누르며 눈을 지그시 감는다.
            habit.armL.x = sin(clock * 7) * 0.32 * ease
            habit.armR.x = sin(clock * 7 + .pi) * 0.32 * ease
            habitShut = whole && p >= 0.15 && p <= 0.85
            habit.head.x = 0.06 * ease
        case "wag":
            // 꼬리를 붕붕 흔들고 몸이 살짝 따라 흔들린다.
            habit.tail = sin(t * 20) * 0.5 * ease
            habit.tilt.z = sin(t * 20 + 1) * 0.025 * ease
        case "bubble":
            // 거품을 따라 고개를 살짝 들었다 내린다.
            habit.head.x = -0.12 * ease
        case "rustle":
            // 나뭇잎 살랑(숲 정원 거북): 몸을 좌우로 빠르게 흔들어 등 위 나무와 풀을 살랑인다. 몸(장면 몸 노드)째 흔들어 등 위 새도 같이 흔들린다.
            // 2도쯤 떨던 때는 바탕화면 크기에서 거의 안 보였다(EOLLA-342). 강아지가 물 털듯 4도쯤 흔들며 흔들 때마다 살짝 들썩인다.
            habit.tilt.z = sin(clock * 18) * 0.07 * ease
            habit.tilt.y = sin(clock * 9 + 0.8) * 0.04 * ease
            habit.lift = abs(sin(clock * 9)) * 0.35 * ease
            habit.head.z = -sin(clock * 18) * 0.05 * ease
        case "fish":
            // 물고기 구경(산호 정원 거북): 등 위 물고기가 빨리 헤엄치는 동안(moveBuddy) 고개를 들어 좌우로 따라 본다.
            // 버릇 길이 목록에 이름이 없어 버릇이 시작하자마자 끝나 아무 동작도 없었다(EOLLA-342).
            habit.head = SCNVector3(-0.2 * ease, sin(clock * 3.5) * 0.25 * ease, 0)
        case "banana":
            // 바나나 자세(하프물범): 엎드린 채 고개와 꼬리를 함께 들어 몸을 바나나처럼 휘고, 옆에 펼친 앞지느러미를 파닥이며 몸을 좌우로 흔든다.
            // 정면에서는 꼬리가 몸에 가려 고개만 살짝 드는 것처럼 약했다(EOLLA-342). 몸 앞을 더 들고 지느러미를 크게 파닥인다.
            let flap = max(0, sin(clock * 9)) * 0.6 * ease
            // 고개만 크게 들면 머리 아래가 몸에서 떠 보여, 고개는 조금만 들고 몸 앞을 함께 든다.
            habit.head.x = -0.2 * ease
            habit.tailUp = 0.6 * ease
            habit.tilt = SCNVector3(-0.16 * ease, 0, sin(clock * 5) * 0.06 * ease)
            habit.armL = SCNVector3(0, 0, -flap)
            habit.armR = SCNVector3(0, 0, flap)
        case "proud":
            // 상아 자랑(바다코끼리): 턱을 들어 상아를 내보이고 고개를 천천히 좌우로 돌리며 가슴을 부풀린다.
            habit.head = SCNVector3(-0.28 * ease, sin(clock * 4) * 0.18 * ease, 0)
            habit.puff = 1 + 0.06 * ease
        case "wave":
            // 인사(점박이물범): 오른쪽 앞지느러미를 바깥 위로 들어 흔들고, 고개를 그쪽으로 갸웃하며 몸은 반대쪽으로 살짝 기운다.
            // 팔이 짧아 몸 앞으로 모으는 동작(배 톡톡, 박수)은 몸에 가려 알아보기 어려웠다(사용자 의견, 2026-12-17). 옆으로 들면 짧아도 크게 보인다.
            habit.armR = SCNVector3(-0.25 * ease, 0, (1.35 + sin(clock * 10) * 0.35) * ease)
            habit.head = SCNVector3(-0.06 * ease, 0, 0.16 * ease)
            habit.tilt.z = -0.05 * ease
        case "slowblink":
            // 천천히 눈을 감았다 뜨는 고양이 인사. 고개를 살짝 숙이고 꼬리 끝을 톡톡.
            habitShut = whole && p > 0.3 && p < 0.7
            habit.head.x = 0.1 * ease
            habit.tail = sin(t * 9) * 0.12 * ease
        case "puff":
            // 털을 부풀리며 도리도리. 부풀리기는 숨쉬기 노드(bounce)에 곱한다. 전에는 숨쉬기가 몸 크기를 덮어써 부풀지 않았다.
            // 새는 몸이 작아 7%로는 티가 나지 않는다. 다른 종의 두 배인 14%로 부풀리고 날개까지 부르르 턴다.
            habit.puff = 1 + (keyFlies ? 0.14 : 0.07) * ease
            habit.head.y = sin(t * 14) * 0.18 * ease
            if keyFlies {
                let shiver = (0.28 + 0.16 * sin(t * 40)) * ease
                habit.flaps = (shiver, shiver)
                habit.tilt.z = sin(t * 28) * 0.03 * ease
            }
        case "peck":
            // 콕콕: 몸을 숙여 바닥을 빠르게 세 번 쪼고, 고개를 번쩍 들어 이쪽저쪽을 살핀다.
            let down = Self.envelope(clock - 0.05, rise: 0.2, hold: 0.95, fall: 0.2) * fade
            let dips = (0..<3).reduce(CGFloat(0)) { $0 + Self.pulse(clock - 0.3 - CGFloat($1) * 0.3, 0.2) } * fade
            let alert = Self.envelope(clock - 1.45, rise: 0.08, hold: 0.7, fall: 0.15) * fade
            habit.bow = (0.4 * down + 0.22 * dips) * (0.45 + 0.55 * headHeight)
            habit.head.x = 0.3 * down + 0.4 * dips * (0.5 + 0.5 * headHeight) - 0.1 * alert
            habit.head.y = (0.45 - 0.8 * Self.smoothstep((clock - 1.8) / 0.1)) * alert
            habit.tailUp = 0.35 * (Self.pulse(clock - 1.45, 0.16) + Self.pulse(clock - 1.65, 0.16)) * fade
        case "preen":
            // 깃 고르기: 고개를 뒤로 돌려 어깨 깃에 부리를 묻고 잘게 비빈다. 그쪽 날개를 살짝 들어 준다.
            // 늘 왼쪽(화면에서 보이는 쪽)이다. 반대쪽으로 돌리면 몸 뒤로 숨는다. 더 뒤로 돌리면 얼굴이 사라지고 뺨 점이 눈처럼 보였다.
            let turn = Self.envelope(clock - 0.05, rise: 0.22, hold: 2.35, fall: 0.25) * fade
            let nibble = max(0, sin(clock * 5.2)) * turn
            habit.head = SCNVector3((0.34 + 0.1 * sin(clock * 34) * nibble) * turn, (-1.25 + 0.12 * sin(clock * 5.2)) * turn, 0.12 * turn)
            habit.wings.left = (0.17 + 0.03 * sin(clock * 34) * nibble) * turn
            habit.flaps.left = 0.14 * turn
            habit.tilt.z = -0.05 * turn
            habitShut = whole && turn >= 0.9
        case "flick":
            // 날개 툭툭: 반쯤 편 날개와 꼬리를 두 번 빠르게 톡톡 친다.
            let beat = (Self.pulse(clock - 0.08, 0.24) + Self.pulse(clock - 0.4, 0.24)) * fade
            habit.wings = (0.6 * beat, 0.6 * beat)
            habit.flaps = (0.75 * beat, 0.75 * beat)
            habit.twist = 0.8 * beat
            habit.tailUp = 0.55 * beat
            habit.squat = 0.35 * beat
        case "chirp":
            // 짹짹: 몸을 곧추세우고 세 번 울 때마다 고개와 꼬리를 까딱이며 음표를 하나씩 띄운다. 부리는 벌리지 않는다.
            let stand = Self.envelope(clock, rise: 0.15, hold: 1.4, fall: 0.2) * fade
            let calls: [CGFloat] = [0.2, 0.55, 1.05]
            let call = calls.reduce(CGFloat(0)) { $0 + Self.pulse(clock - $1, 0.26) } * fade
            habit.bow = -0.14 * stand
            // 머리가 낮은 아기와 꼬마는 덜 젖힌다. 턱과 가슴 사이가 벌어져 입을 연 것처럼 보였다.
            habit.head = SCNVector3(-0.03 * stand - (0.07 + 0.1 * headHeight) * call, 0, 0.06 * stand)
            habit.puff = 1 + 0.05 * call
            habit.wings = (0.14 * call, 0.14 * call)
            habit.flaps = (0.1 * call, 0.1 * call)
            habit.tailUp = 0.4 * call
            if quirkCut == nil, quirkBeat < calls.count, clock >= calls[quirkBeat] {
                quirkBeat += 1
                singNote()
            }
        case "reach":
            // 한쪽 기지개: 보이는 쪽 날개와 다리를 뒤로 길게 뻗고 버틴다. 새가 쉬다 말고 하는 기지개다.
            // 독수리는 몸이 넓어 뻗는 쪽으로 기울면 딛은 발이 바닥에서 뜬다. 딛은 발 쪽으로 기댄다. 날개는 세워서 깃이 한 장씩 다 보이게 한다.
            // 다리가 짧은 올빼미는 뒤로 뻗으면 발끝이 바닥 아래로 내려가므로, 반대쪽으로 몸을 기대며 발을 앞으로 쭉 내밀고 발가락을 든다.
            let out = Self.envelope(clock - 0.05, rise: 0.4, hold: 1.25, fall: 0.4) * fade
            habit.wings.left = out
            if keyStruts { habit.twist = 0.9 * out }
            habit.flaps.left = (-0.5 + 0.03 * sin(clock * 22)) * out
            habit.legs.left = (keyToddles ? -0.36 : 0.95) * out
            habit.bow = (keyToddles ? -0.04 : 0.12) * out
            habit.tilt.z = (keyStruts ? -0.05 : keyToddles ? -0.07 : 0.1) * out
            habit.head = SCNVector3(-0.1 * out, 0.1 * out, (keyStruts ? 0.05 : -0.1) * out)
        case "bathe":
            // 목욕: 배를 바닥에 붙이고 반쯤 편 날개를 파르르 떨며 몸을 비빈다. 참새는 물에서도 모래에서도 이렇게 씻는다.
            let low = Self.envelope(clock - 0.02, rise: 0.18, hold: 2.05, fall: 0.25) * fade
            let shake = low * (0.45 + 0.55 * max(0, sin(clock * 5.6)))
            habit.squat = low
            habit.puff = 1 + 0.08 * low
            habit.wings = (0.5 * low, 0.5 * low)
            let beat = (0.25 + 0.4 * sin(clock * 46)) * shake
            habit.flaps = (beat, beat)
            habit.twist = 0.7 * low
            habit.tilt = SCNVector3(0, sin(clock * 13) * 0.07 * shake, sin(clock * 26) * 0.05 * shake)
            habit.head = SCNVector3((0.12 + 0.12 * sin(clock * 11)) * low, 0, sin(clock * 13 + 1) * 0.12 * shake)
            habit.tailUp = 0.2 * sin(clock * 26) * shake
        case "quiver":
            // 조르기: 배고픈 새끼 새처럼 몸을 낮추고 부리를 든 채, 반쯤 편 날개를 파르르 떤다.
            let low = Self.envelope(clock - 0.02, rise: 0.2, hold: 1.7, fall: 0.25) * fade
            habit.squat = 0.55 * low
            habit.bow = -0.1 * low
            habit.head = SCNVector3((-0.3 - 0.06 * sin(clock * 7)) * low, 0, 0.1 * sin(clock * 3.5) * low)
            habit.wings = (0.58 * low, 0.58 * low)
            let beat = (0.34 + 0.3 * sin(clock * 50)) * low
            habit.flaps = (beat, beat)
            habit.twist = 0.7 * low
            habit.tailUp = 0.1 * sin(clock * 50) * low
        case "hmph":
            // 흥(독수리): 눈을 감고 턱을 들며 고개를 돌려 외면한다. 조금 뒤 눈을 뜨고 보는 사람을 슬쩍 곁눈질한다. 관심 없는 척해도 신경은 쓴다.
            let away = Self.envelope(clock - 0.05, rise: 0.28, hold: 1.15, fall: 0.35) * fade
            let peek = Self.envelope(clock - 1.75, rise: 0.25, hold: 0.5, fall: 0.35) * fade
            habit.head = SCNVector3(-0.18 * away - 0.02 * peek, 0.62 * away - 0.42 * peek, -0.04 * away)
            habit.bow = -0.07 * away
            habit.tilt.y = 0.1 * away
            habit.puff = 1 + 0.03 * away
            habit.tailUp = 0.3 * Self.pulse(clock - 0.1, 0.4) * fade
            habitShut = whole && away >= 0.55
        case "gaze":
            // 먼 산 보기(독수리): 턱을 들고 먼 곳을 이쪽에서 저쪽으로 천천히 훑어본 뒤 눈을 지그시 감았다 뜬다.
            let lift = Self.envelope(clock, rise: 0.7, hold: 2.6, fall: 0.8) * fade
            habit.head = SCNVector3(-0.16 * lift, (0.42 - 0.75 * Self.smoothstep((clock - 0.9) / 1.4)) * lift, 0)
            habit.bow = -0.05 * lift
            habitShut = whole && clock >= 2.6 && clock <= 3.3
        case "groom":
            // 깃 고르기(독수리): 고개를 어깨 뒤로 돌려 날개깃을 한 올씩 천천히 빗는다. 참새의 preen보다 느리고, 떨지 않는다.
            let turn = Self.envelope(clock - 0.05, rise: 0.5, hold: 2.4, fall: 0.5) * fade
            let comb = sin(clock * 3.6)
            habit.head = SCNVector3((0.3 + 0.12 * comb) * turn, (-1.15 + 0.1 * comb) * turn, 0.1 * turn)
            habit.wings.left = 0.16 * turn
            habit.flaps.left = 0.12 * turn
            habit.tilt.z = -0.04 * turn
            habitShut = whole && turn >= 0.9
        case "talon":
            // 발톱 살피기(독수리): 왼발을 앞으로 들어 발끝을 내려다보고, 이만하면 됐다는 듯 턱을 들며 내려놓는다.
            let up = Self.envelope(clock - 0.05, rise: 0.4, hold: 1.4, fall: 0.4) * fade
            let look = Self.envelope(clock - 0.2, rise: 0.35, hold: 0.95, fall: 0.3) * fade, proud = Self.envelope(clock - 1.6, rise: 0.3, hold: 0.3, fall: 0.35) * fade
            habit.legs.left = (-0.8 + 0.12 * sin(clock * 7) * look) * up
            habit.feet.left = up
            habit.tilt.z = -0.05 * up
            habit.head = SCNVector3(0.2 * look - 0.14 * proud, -0.3 * look, 0)
        case "unfurl":
            // 날개 자랑(독수리): 가슴을 펴고 두 날개를 천천히 활짝 펼쳐 보인 뒤, 당연하다는 듯 천천히 접는다. 날개를 세워(twist) 앞에서 깃이 한 장씩 다 보이게 한다.
            let out = Self.envelope(clock - 0.05, rise: 0.7, hold: 1.5, fall: 0.85) * fade
            habit.wings = (out, out)
            let beat = (0.55 + 0.05 * sin(clock * 5)) * out
            habit.flaps = (beat, beat)
            habit.twist = 1.25 * out
            habit.bow = -0.08 * out
            habit.head = SCNVector3(-0.1 * out, 0.3 * out, 0)
            habit.tailUp = 0.15 * out
        case "rouse":
            // 깃 털기(독수리): 깃을 천천히 세웠다가 온몸을 부르르 털고 가라앉힌다. 비나 눈을 맞은 뒤에도 한다.
            let swell = Self.envelope(clock, rise: 0.55, hold: 0.8, fall: 0.6) * fade
            let shake = Self.envelope(clock - 0.55, rise: 0.12, hold: 0.5, fall: 0.4) * fade
            habit.puff = 1 + 0.07 * swell
            habit.wings = (0.16 * swell, 0.16 * swell)
            let ruffle = 0.12 * swell + 0.1 * sin(clock * 36) * shake
            habit.flaps = (ruffle, ruffle)
            habit.tilt = SCNVector3(0, sin(clock * 24) * 0.05 * shake, sin(clock * 24 + 1) * 0.035 * shake)
            habit.head = SCNVector3(0.06 * swell, -sin(clock * 24 + 0.6) * 0.16 * shake, 0)
            habit.tail = sin(clock * 24) * 0.12 * shake
            habitShut = whole && shake >= 0.5
        case "swivel":
            // 고개 돌리기(올빼미): 몸은 가만히 두고 고개만 보는 사람 앞을 지나 등 뒤까지 천천히 돌린다. 뒤를 지그시 보다가 제자리로 돌아와 조금 지나쳤다 멈추고, 아무 일 없다는 듯 눈을 한 번 깜빡인다.
            let back = Self.smoothstep((clock - 0.1) / 0.9) - Self.smoothstep((clock - 1.75) / 0.75)
            habit.head = SCNVector3(-0.04 * back * fade, (-2.35 * back + 0.16 * Self.pulse(clock - 2.35, 0.5)) * fade, 0)
            habitShut = whole && clock > 2.6 && clock < 2.82
        case "tilt":
            // 크게 갸웃(올빼미): 고개를 한쪽으로 거의 눕힐 만큼 기울여 바라보다가, 반대쪽으로 더 크게 눕힌다. 기울인 만큼 고개를 들어 올려 뺨이 어깨에 묻히지 않는다.
            let first = Self.smoothstep((clock - 0.08) / 0.5) - Self.smoothstep((clock - 1.2) / 0.5)
            let second = Self.smoothstep((clock - 1.25) / 0.55) - Self.smoothstep((clock - 2.4) / 0.5)
            let lean = (0.85 * first - 1.05 * second) * fade
            habit.head = SCNVector3(-0.03 * (first + second) * fade, 0, lean)
            habit.shift = SCNVector3(-0.5 * lean, 1.1 * abs(sin(lean)), 0.5 * abs(lean))
            habit.tilt.z = 0.03 * lean
            habitShut = whole && (clock > 0.75 && clock < 0.92 || clock > 2 && clock < 2.17)
        case "bob":
            // 거리 가늠하기(올빼미): 얼굴은 앞을 본 채 고개만 좌우 위아래로 둥글게 옮긴다. 올빼미는 눈을 굴리지 못해 이렇게 거리를 가늠한다.
            let on = Self.envelope(clock - 0.02, rise: 0.35, hold: 1.95, fall: 0.4) * fade, w = clock * 2 * .pi * 1.05
            habit.shift = SCNVector3(1.15 * sin(w) * on, (0.35 - 0.55 * cos(2 * w)) * on, (0.5 + 0.35 * cos(w)) * on)
            habit.head = SCNVector3(0.05 * on, 0, -0.1 * sin(w) * on)
        case "hoot":
            // 우우 울기(올빼미): 가슴을 부풀리고 고개를 조금 숙이며 길게, 짧게 두 번, 다시 길게 운다. 길게 울 때는 눈을 지그시 감는다. 울 때마다 음표를 하나씩 띄운다.
            let calls: [(at: CGFloat, length: CGFloat)] = [(0.3, 0.6), (1.12, 0.24), (1.42, 0.24), (1.75, 0.8)]
            let call = calls.reduce(CGFloat(0)) { $0 + Self.envelope(clock - $1.at, rise: 0.1, hold: $1.length - 0.2, fall: 0.1) } * fade
            let ready = Self.envelope(clock, rise: 0.25, hold: 2.3, fall: 0.35) * fade
            habit.puff = 1 + 0.03 * ready + 0.05 * call
            habit.bow = 0.05 * ready + 0.05 * call
            habit.head = SCNVector3(-0.05 * ready + 0.1 * call, 0, 0)
            habit.wings = (0.05 * call, 0.05 * call)
            habit.tailUp = 0.12 * call
            habitShut = whole && (clock > 0.36 && clock < 0.86 || clock > 1.81 && clock < 2.5)
            if quirkCut == nil, quirkBeat < calls.count, clock >= calls[quirkBeat].at {
                quirkBeat += 1
                singNote()
            }
        case "slim":
            // 화들짝(올빼미): 놀라면 깃을 바짝 붙여 길쭉하고 홀쭉해진 채 굳는다. 눈치를 살피다 별일 없으면 후 하고 원래대로 동그래진다.
            let thin = (Self.smoothstep((clock - 0.03) / 0.14) - Self.smoothstep((clock - 1.75) / 0.3)) * fade
            let sigh = Self.envelope(clock - 1.95, rise: 0.2, hold: 0.1, fall: 0.35) * fade
            habitSlim = thin
            habit.shift.y = 0.5 * thin
            habit.head.y = (0.4 * Self.smoothstep((clock - 0.7) / 0.18) - 0.95 * Self.smoothstep((clock - 1.15) / 0.22) + 0.55 * Self.smoothstep((clock - 1.7) / 0.25)) * fade
            habit.puff = 1 + 0.08 * sigh
            habit.tilt.z = sin(clock * 30) * 0.025 * sigh
            habitShut = whole && clock > 2.05 && clock < 2.3
        case "nod":
            // 꾸벅꾸벅(올빼미): 눈이 스르르 감기며 고개가 떨어지다 번쩍 들고, 아닌 척하다가 한 번 더 존다. 마지막에는 고개를 잘게 털어 잠을 쫓는다.
            func doze(_ from: CGFloat, _ length: CGFloat) -> CGFloat { Self.smoothstep((clock - from) / length) - Self.smoothstep((clock - from - length) / 0.13) }
            let down = (0.36 * doze(0.35, 1) + 0.46 * doze(1.85, 1)) * fade
            let awake = Self.envelope(clock - 2.95, rise: 0.08, hold: 0.35, fall: 0.25) * fade
            habit.head = SCNVector3(down - 0.06 * awake, sin(clock * 26) * 0.13 * awake, 0.35 * down)
            habit.shift = SCNVector3(0, -0.9 * down, 0.9 * down)
            habit.bow = 0.12 * down
            habit.puff = 1 + 0.05 * Self.envelope(clock - 0.3, rise: 0.8, hold: 1.6, fall: 0.2) * fade
            habitShut = whole && (clock > 0.3 && clock < 1.38 || clock > 1.8 && clock < 2.88)
        case "sweep":
            // 큰 꼬리를 크게 천천히 휘두른다.
            habit.tail = sin(clock * 5.2) * 0.6 * ease
            habit.head.z = 0.08 * ease
        case "flop":
            // 축 늘어지며 눈을 감는다(안기면 축 늘어지는 인형 고양이). 몸은 눌려 퍼지고 고개가 옆으로 툭 떨어진다.
            // 몸을 통째로 13도 기울이던 때는 넘어지는 판자 같았고, 한쪽 발이 뜨고 꼬리가 바닥 아래로 14pt 내려갔다(EOLLA-365).
            // 몸은 조금만 기울이고 꼬리는 그만큼 되돌려 바닥에 붙여 둔다.
            let slump = Self.smoothstep(min(p / 0.3, (1 - p) / 0.22)) * fade
            habitSag = 0.17 * slump
            habit.tilt.z = -0.04 * slump
            habit.tailRoll = 0.04 * slump
            habit.head = SCNVector3(0.14 * slump, 0, -0.3 * slump)
            habit.armL.z = -0.14 * slump
            habit.armR.z = 0.14 * slump
            habitShut = whole && ease >= 0.5
        case "bounce":
            // 제자리에서 콩콩 두 번 뛴다.
            habit.lift = abs(sin(p * .pi * 2)) * 1.6 * fade
            habit.armL.z = -0.35 * ease
            habit.armR.z = 0.35 * ease
        case "wiggle":
            // 엉덩이를 씰룩씰룩.
            habit.tilt.z = sin(t * 16) * 0.07 * ease
            habit.tilt.y = sin(t * 16 + 0.6) * 0.06 * ease
            habit.tail = sin(t * 16) * 0.3 * ease
        case "beg":
            // 앞발을 들고 고개를 갸웃.
            habit.armL = SCNVector3(-0.9 * ease, 0, (-0.15 + sin(t * 10) * 0.08) * ease)
            habit.armR = SCNVector3(-0.9 * ease, 0, (0.15 + sin(t * 10 + 1) * 0.08) * ease)
            habit.head.z = 0.25 * ease
        case "spin":
            // 제자리에서 한 바퀴 빙글.
            let turn = p < 0.5 ? 2 * p * p : 1 - pow(-2 * p + 2, 2) / 2
            habit.tilt.y = turn * .pi * 2
            habit.lift = sin(p * .pi) * 0.5
        default:
            endQuirk()
        }
        return habit
    }

    // 버릇을 끝낸다. 고개, 팔, 꼬리, 몸은 sitPose가 다음 프레임부터 바탕 자세로 이어 옮긴다.
    // abrupt면(걷기, 들림, 잠 모델로 바뀔 때) 버릇이 남긴 몸과 팔의 각도를 바로 되돌린다. 그때는 sitPose가 몸을 맡지 않는다.
    private func endQuirk(abrupt: Bool = false) {
        guard quirk != nil else { return }
        quirk = nil
        quirkCut = nil
        // 새는 도중에 끊겨도 남은 자세를 carryPose가 녹인다.
        splicing = keyFlies
        defer { refreshFrameRate() }
        if abrupt, !keyFlies {
            body.eulerAngles = SCNVector3Zero
            body.position.y = 0
            for name in ["armL", "armR"] { parts[name]?.eulerAngles = SCNVector3Zero }
            parts["head"]?.eulerAngles.y = 0
            parts["tail"]?.eulerAngles.z = 0
        }
        habitShut = false
        habitSag = 0
        habitSlim = 0
        parts["tongue"]?.isHidden = true
        parts["tongue"]?.scale = SCNVector3(1, 1, 1)
    }

    private func idleMoments() {
        guard parts["head"] != nil else { return }
        // 품종 버릇이 있으면 하품과 기지개 사이에 끼워 넣는다(몇 분에 한 번).
        let count = Self.model(key)?.quirk == nil ? 2 : 4
        // 관리 화면과 도감은 잠깐 들여다보는 곳이라 2에서 34초(평균 18초)마다 보여 준다. 바탕화면은 15에서 115초마다다.
        // 다음 때를 따로 기억해 두고 남은 만큼만 기다린다. 바탕화면에서는 6에서 15초마다 걷고 앉을 때 animate가 동작을 모두 지우는데,
        // 그때마다 40에서 90초를 처음부터 다시 세서 하품과 기지개가 거의 나오지 않았다. 걷는 동안 때가 지났으면 앉고 잠시 뒤에 한다.
        // 참새는 잠시도 가만히 있지 않으므로 더 자주 한다. 갈매기는 그보다 조금 느긋하다. 독수리와 올빼미는 더 뜸하지만 하품과 기지개뿐인 종족보다는 자주 한다.
        let gap: ClosedRange<Double> = switch Self.flight(key) {
        case .sparrow: displayOnly ? 4...12 : 9...38
        case .gull: displayOnly ? 5...12 : 11...38
        case .eagle: displayOnly ? 5...16 : 14...60
        case .owl: displayOnly ? 5...16 : 14...70
        case nil: displayOnly ? 2...34 : 15...115
        }
        let now = CACurrentMediaTime()
        if momentAt == 0 || momentAt < now - 600 { momentAt = now + .random(in: gap); momentStep = .random(in: 0..<count) }
        let moment = SCNAction.run { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.liveMood.roams, self.liveWork == nil, self.key != "egg", !self.keyIsWalk, !self.keyIsSleep, self.mealID == nil else { return }
                // 쓰다듬는 동안 때가 되면 이번 동작은 건너뛰고 다음 때를 센다. 전에는 쓰다듬기가 끝날 때 animate가 다시 세기 시작했다.
                if !self.livePetting { self.playMoment(self.momentStep % count) }
                self.momentAt = CACurrentMediaTime() + .random(in: gap)
                self.momentStep += 1
                self.idleMoments()
            }
        }
        body.runAction(.sequence([.wait(duration: max(1.5, momentAt - now)), moment]), forKey: "moments")
    }

    // 쉬는 동안의 작은 동작 하나. 순서는 하품, 기지개이고, 품종 버릇이 있으면 [하품, 버릇, 기지개, 버릇]이다.
    // 혀 날름은 혀를 깔짝대는 것처럼 보여 뺐다(EOLLA-351).
    // 하품과 기지개는 쉬는 박자(초당 30장)에서 하면 뚝뚝 끊겨 보여 하는 동안만 boost로 올린다(EOLLA-207).
    private func playMoment(_ step: Int) {
        if keyFlies {
            lastMoment = birdMoment()
            perform(lastMoment)
            return
        }
        let quirky = Self.model(key)?.quirk != nil
        switch quirky ? [0, 3, 2, 3][step % 4] : [0, 2][step % 2] {
        case 0:
            // 하품: 고개를 들며 눈을 감았다 뜬다. 고개는 sitPose가, 눈은 stepLids가 맞춘다(yawnAt).
            boost(1.6)
            yawnAt = CACurrentMediaTime()
        case 2:
            playStretch()
        default:
            playQuirk()
        }
    }

    private func perform(_ name: String) {
        switch name {
        case "stretch": playStretch()
        case "flutter": startFlutter()
        // 새는 콩 뛰거나(참새) 발을 떼며(독수리와 올빼미) 돌아앉는 일이 잦다. 다 돌아앉은 뒤에 한다(sitPose).
        case _ where keyFlies && driving: nextAct = name
        default: playQuirk(name)
        }
    }

    // 앉아 쉬는 동안 하는 짓의 이름. 펫 작업실의 단추와 상태 검사(모두 길이가 있는지)가 쓴다.
    static func habits(_ id: String) -> [String] {
        switch flight(id) {
        case .sparrow: ["flutter", "chirp", "peck", "preen", "flick", "bathe", "puff", "reach", "stretch", "quiver"]
        case .eagle: ["hmph", "gaze", "groom", "talon", "unfurl", "rouse", "reach", "stretch", "quiver"]
        case .gull: ["flutter", "longcall", "paddle", "peek", "groom", "oneleg", "waggle", "shake", "lunge", "stretch", "toss", "plead"]
        case .owl: ["flutter", "swivel", "tilt", "bob", "hoot", "slim", "nod", "preen", "puff", "reach", "stretch", "quiver"]
        case nil: [model(id)?.quirk, "stretch"].compactMap { $0 }
        }
    }

    #if DEBUG
    // 펫 작업실에서 쉬는 동안의 짓을 하나씩 골라 본다(PetLabView). acts는 마지막으로 받은 번호다.
    fileprivate var acts = 0
    fileprivate func rehearse(_ name: String) {
        endQuirk()
        perform(name)
    }
    #endif

    // 새가 쉬는 동안 할 짓을 하나 고른다. 바로 앞에 한 것은 빼고, 자주 하는 짓은 여러 번 적어 더 자주 나오게 한다.
    // 시무룩하면(배고프거나 목마름) 먹을 것을 찾아 바닥만 쪼고, 다 자라지 않았으면 날개를 떨며 조르기도 한다. 추우면 몸을 부풀려 떨고, 비나 눈이 오면 목욕을 더 자주 한다.
    // 제자리에서 퍼덕이기는 관리 창과 도감에서만 한다. 바탕화면에서는 진짜로 날아다닌다(DesktopPetController.takeOff).
    // 독수리는 배고파도 조르지 않고 흥 하고 돌아서거나 먼 산을 본다. 자존심을 아직 모르는 아기만 날개를 떨며 조른다.
    private func birdMoment() -> String {
        if keySwaggers { return gullMoment() }
        if keyToddles { return owlMoment() }
        if keyStruts {
            if sulky { return Self.model(key)?.stage == "baby" && lastMoment != "quiver" ? "quiver" : lastMoment == "hmph" ? "gaze" : "hmph" }
            var list = liveMood == .cold ? ["rouse", "rouse", "gaze", "groom"] : ["gaze", "gaze", "unfurl", "unfurl", "groom", "groom", "hmph", "talon", "reach", "rouse"]
            if liveMood == .rainy || liveMood == .snowy { list += ["rouse", "rouse", "rouse"] }
            return list.filter { $0 != lastMoment }.randomElement() ?? "gaze"
        }
        if sulky { return Self.model(key)?.stage == "grown" || lastMoment == "quiver" ? "peck" : "quiver" }
        var list = liveMood == .cold ? ["puff", "puff", "peck", "preen", "chirp"]
            : ["peck", "peck", "peck", "preen", "preen", "flick", "flick", "chirp", "chirp", "reach", "stretch", "puff", "bathe"]
        if liveMood == .rainy || liveMood == .snowy { list += ["bathe", "bathe", "puff"] }
        if displayOnly { list += ["flutter", "flutter"] }
        return list.filter { $0 != lastMoment }.randomElement() ?? "peck"
    }

    // 올빼미가 쉬는 동안 할 짓. 바닥을 쪼거나 바쁘게 움직이지 않고, 가만히 있다가 고개를 크게 돌리거나 눕히고 운다.
    // 밤에 움직이는 새라 낮(6시에서 18시)에는 자주 꾸벅꾸벅 졸고, 밤에는 더 자주 운다. 시무룩하면 갸웃하며 바라보고, 다 자라지 않았으면 날개를 떨며 조르기도 한다.
    private func owlMoment() -> String {
        if sulky {
            if Self.model(key)?.stage != "grown", lastMoment != "quiver" { return "quiver" }
            return lastMoment == "tilt" ? "nod" : "tilt"
        }
        let day = (6..<18).contains(Calendar.current.component(.hour, from: .now))
        var list = liveMood == .cold ? ["puff", "puff", "hoot", "nod", "preen", "tilt"]
            : ["swivel", "swivel", "swivel", "tilt", "tilt", "tilt", "bob", "bob", "hoot", "hoot", "preen", "preen", "nod", "puff", "reach", "stretch", "slim"]
        list += day ? ["nod", "nod"] : ["hoot"]
        if liveMood == .rainy || liveMood == .snowy { list += ["puff", "puff"] }
        if displayOnly { list += ["flutter", "flutter"] }
        return list.filter { $0 != lastMoment }.randomElement() ?? "tilt"
    }

    // 기지개: 몸을 위로 늘이며 두 팔을 벌렸다 내린다. 쉬다가 하거나, 푹 자고 깨어날 때 한다.
    // 몸은 stepRest가, 팔은 sitPose(먹이 연출에서는 tick)가 세기(stretchReach)를 따라 그린다.
    // 전에는 몸에 동작으로 걸어 숨쉬기와 같은 몸 크기를 서로 덮어썼다. 늘인 몸이 0.45초 만에 숨쉬기 크기로 4% 툭 줄었다(EOLLA-304 측정).
    private func playStretch() {
        boost(1.4)
        // 켜던 기지개가 남아 있으면 그 세기에서 이어 켠다(smoothstep의 거꾸로). 처음부터 다시 켜면 깨자마자 다시 잠들었다 깰 때 늘였던 몸이 한 프레임에 돌아왔다.
        let now = CACurrentMediaTime(), reach = min(1, max(0, Double(stretchReach(now))))
        stretchAt = now - 0.45 * (0.5 - sin(asin(1 - 2 * reach) / 3))
        stretchCut = nil
    }

    // 기지개의 세기(0에서 1). 0.45초에 늘이고 0.4초 머문 뒤 0.4초에 내린다. 끊기면(stretchCut) 0.25초에 걸쳐 거둔다.
    private func stretchReach(_ now: CFTimeInterval) -> CGFloat {
        guard let at = stretchAt else { return 0 }
        let reach = Self.envelope(CGFloat(now - at), rise: 0.45, hold: 0.4, fall: 0.4)
        guard let cut = stretchCut else { return reach }
        return reach * (1 - Self.smoothstep(CGFloat(now - cut) / 0.25))
    }

    // 떠는 동작을 거는 노드. 새는 몸의 기울기를 매 프레임 스스로 정한다(자판 쪼기, 기대기, 날갯짓). 몸에 걸면 떠는 동안 숙인 몸이 한 프레임에 벌떡 섰다가 도로 숙었다.
    private var shiverNode: SCNNode { keyFlies ? bounce : body }

    private func shiver(_ amount: CGFloat, _ count: Int) -> SCNAction {
        guard gull != nil else { return Self.shiver(amount, count) }
        // 갈매기는 고개, 목, 몸이 차례로 떨린다(PetGull).
        let long = Double(count) * 0.1 + 0.05
        return .sequence([.run { [weak self] _ in DispatchQueue.main.async { self?.gull?.shiver(Float(amount), Float(long)) } }, .wait(duration: long)])
    }
    static func shiver(_ amount: CGFloat, _ count: Int) -> SCNAction {
        let shake = SCNAction.sequence([.rotateTo(x: 0, y: 0, z: amount, duration: 0.05), .rotateTo(x: 0, y: 0, z: -amount, duration: 0.05)])
        return .sequence([.repeat(shake, count: count), .rotateTo(x: 0, y: 0, z: 0, duration: 0.05)])
    }

    // 추울 때의 작은 떨림. idleMoments와 같이 다음 때를 기억해 두고 남은 만큼만 기다린다.
    private func scheduleShiver() {
        let now = CACurrentMediaTime()
        if shiverAt < now - 600 { shiverAt = now + .random(in: 30...150) }
        let next = SCNAction.run { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.liveMood == .cold else { return }
                self.shiverAt = CACurrentMediaTime() + .random(in: 60...150)
                self.scheduleShiver()
            }
        }
        let speedUp = SCNAction.run { [weak self] _ in DispatchQueue.main.async { self?.boost(0.6) } }
        shiverNode.runAction(.sequence([.wait(duration: max(1.5, shiverAt - now)), speedUp, shiver(0.025, 4), next]), forKey: "shiver")
    }

    // 눈을 감고 뜨는 것은 여기 한 곳에서만 정한다. 졸음, 쓰다듬기, 하품, 버릇, 깜빡임 가운데 하나라도 감아야 하면 감고 모두 아니면 뜬다.
    // 전에는 저마다 눈꺼풀을 숨기고 보여서, 몇 초마다 도는 깜빡임이 끝나며 하품하거나 버릇으로 감은 눈까지 뜨게 했다(EOLLA-361).
    // 깜빡임은 눈을 뜬 지 2에서 5.2초마다 0.12초 감는다. 버릇을 하는 동안은 버릇이 눈을 감기 직전에 깜빡여 겹쳐 보이지 않게 미룬다. 먹는 동안은 먹이 연출이 감을 때를 정한다(mealShut).
    private func stepLids(_ now: CFTimeInterval) {
        guard let lids = parts["eyesClosed"] else { return }
        let resting = liveMood == .sleepy || liveMood == .asleep
        let shut = mealID != nil ? mealShut : resting || livePetting && liveMood != .held || habitShut || now - yawnAt < 1.4
        if shut || blinkAt < now - 60 {
            blinkAt = now + .random(in: 2...5.2)
        } else if quirk != nil {
            blinkAt = max(blinkAt, now + 0.4)
        } else if now >= blinkAt {
            shutUntil = max(shutUntil, now + 0.12)
            blinkAt = now + 0.12 + .random(in: 2...5.2)
        }
        let open = !shut && now >= shutUntil
        if lids.isHidden != open { lids.isHidden = open }
    }

    // 먹이 연출에서 눈을 감고 뜬다. 프레임 구동이 없는 움직임 줄이기에서는 바로 바꾼다.
    private func shutForMeal(_ shut: Bool) {
        mealShut = shut
        if !driving { parts["eyesClosed"]?.isHidden = !shut }
    }

    // 쓰다듬기가 시작하고 끝날 때. 자세는 sitPose가 세기(petRamp)로, 눈은 stepLids가 옮기므로 여기서는 하던 버릇과 기지개만 0.25초에 걸쳐 거둔다.
    private func pettingChanged(_ petting: Bool) {
        guard petting else { return }
        let now = CACurrentMediaTime()
        if quirk != nil, quirkCut == nil { quirkCut = now }
        if stretchAt != nil, stretchCut == nil { stretchCut = now }
    }

    static let glowColor = NSColor(srgbRed: 1, green: 0.96, blue: 0.84, alpha: 1)
    // 도감에서 아직 만나지 못한 종의 그림자 색. 관리 창의 어두운 바탕보다 한 단계 밝다.
    static let silhouetteColor = NSColor(white: 0.24, alpha: 1)

    // 모델을 바꾸고 지금 색으로 칠한다.
    private func show(_ id: String, sitting: Bool = false, captured: MorphSource? = nil) {
        guard key != id else { return }
        // 모델이 바뀌면(자람, 먹기, 펫 바꾸기) 돌려 본 각도를 버린다. 새 모델은 제 방향에서 크기를 측정한다(fit).
        dropSpin()
        rebuild(id, sitting: sitting, captured: captured)
        key = id
        palette = ""
        previousMood = nil
        applyPaint()
    }

    // 보이는 부위 블록의 장면 기준 범위(화면의 왼쪽, 오른쪽, 아래, 위 끝)와 바닥 가운데 점.
    // 모델을 막 바꾼 직전에는 SCNNode.boundingBox가 아직 0이라 부위마다 도형의 상자를 직접 모은다.
    private typealias Bounds = (minX: CGFloat, maxX: CGFloat, minY: CGFloat, maxY: CGFloat, maxZ: CGFloat, floor: SCNVector3)

    // settled면 자세 이어 주기가 끝난 뒤의 자리로 측정한다(무대 맞춤, 먹이 자리처럼 기억해 두는 값).
    private func worldBounds(excludingTail: Bool = false, includingOutfit: Bool = false, settled: Bool = false) -> Bounds {
        // 갈매기는 목을 뻗거나 엎드리면 크기가 크게 달라진다. 기억해 두는 값은 늘 반듯이 선 자세로 측정한다.
        if settled, gull != nil { return standingStill { worldBounds(excludingTail: excludingTail, includingOutfit: includingOutfit) } }
        var nodes = parts
        // 머리뿐 아니라 치장을 붙이는 모든 부위(PetOutfits.attachParts)의 아이템을 넣는다. 몸통 치장이 몸 밖으로 나와도 잘리지 않는다(EOLLA-298).
        if includingOutfit {
            for part in PetOutfits.attachParts.sorted() {
                for (index, node) in (parts[part]?.childNodes ?? []).enumerated() where node.name == "outfit" {
                    // 흔들리는 마디(PetOutfits.node의 sway 노드)는 따로 합친 노드라, 아래로 내려가며 도형이 있는 노드를 모두 넣는다(EOLLA-302).
                    var count = 0
                    node.enumerateHierarchy { child, _ in
                        guard child.geometry != nil else { return }
                        nodes["outfit-\(part)-\(index)-\(count)"] = child
                        count += 1
                    }
                }
            }
        }
        // 새의 편 날개는 넣지 않는다. 넣으면 퍼덕이거나 날개를 펴는 도중에 맞춘 무대가 날개 끝까지 물러난 채 남고, 생각 풍선이 날갯짓을 따라 떨렸다.
        if keyFlies { for name in Self.wingParts { nodes[name] = nil } }
        guard settled, !morphTracks.isEmpty else { return Self.bounds(of: nodes, relativeTo: sway, excludingTail: excludingTail) }
        return Self.bounds(of: nodes, relativeTo: sway, excludingTail: excludingTail) { [unowned self] node in settledTransform(of: node, to: sway) }
    }

    private static func bounds(of parts: [String: SCNNode], relativeTo root: SCNNode?, excludingTail: Bool = false,
                               transform place: ((SCNNode) -> simd_float4x4)? = nil) -> Bounds {
        // 생각 풍선이 떠 있는 동안 매 프레임 부르므로 배열을 만들지 않고 끝 값만 모은다.
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity, minY = CGFloat.infinity, maxY = -CGFloat.infinity, minZ = CGFloat.infinity, maxZ = -CGFloat.infinity
        for (name, node) in parts where !node.isHidden && !(excludingTail && name == "tail") {
            guard let (low, high) = node.geometry?.boundingBox else { continue }
            // 회전한 상자의 반너비는 변환 축마다 투영한 반너비의 합이다.
            let transform = place?(node) ?? node.simdConvertTransform(matrix_identity_float4x4, to: root)
            let lo = SIMD3<Float>(low), hi = SIMD3<Float>(high)
            let center = transform * SIMD4((lo + hi) * 0.5, 1)
            let half = (hi - lo) * 0.5
            let extent = abs(transform.columns.0 * half.x) + abs(transform.columns.1 * half.y) + abs(transform.columns.2 * half.z)
            minX = min(minX, CGFloat(center.x - extent.x))
            maxX = max(maxX, CGFloat(center.x + extent.x))
            minY = min(minY, CGFloat(center.y - extent.y))
            maxY = max(maxY, CGFloat(center.y + extent.y))
            minZ = min(minZ, CGFloat(center.z - extent.z))
            maxZ = max(maxZ, CGFloat(center.z + extent.z))
        }
        guard minX.isFinite else { return (0, 0, 0, 0, 0, SCNVector3Zero) }
        return (minX, maxX, minY, maxY, maxZ, SCNVector3((minX + maxX) / 2, minY, (minZ + maxZ) / 2))
    }

    // 앉은 몸이 차지하는 자리. 새는 뛰거나 퍼덕이던 몸을 그대로 쓰므로 제자리에 바로 앉은 모습으로 측정한다.
    private func seatBounds() -> Bounds {
        guard keyFlies else { return worldBounds(settled: true) }
        let (place, angles) = (body.position, body.eulerAngles)
        body.position = SCNVector3Zero
        body.eulerAngles = SCNVector3Zero
        defer {
            body.position = place
            body.eulerAngles = angles
        }
        return worldBounds(settled: true)
    }

    // 먹이 자리를 측정하는 걷기 자세. 화면에 붙이지 않는다. 같은 모델로 다시 먹을 때 측정 노드를 재사용한다(EOLLA-285).
    // 전에는 걷기 모델로 바꿔 측정하고 앉은 모델로 되돌려, 먹이를 줄 때마다 펫을 두 번 다시 만들었다.
    private var mealProbe: (id: String, turn: SCNNode, body: SCNNode, parts: [String: SCNNode])?

    // 먹이 연출: 음식이 조금 떨어진 곳에 놓이고, 펫이 그것을 알아본 뒤 걸어가 먹고, 반응한다. 모두 5초 안팎이다.
    // 부위 이름(머리, 몸, 꼬리, 눈꺼풀)만 쓰므로 모든 종족이 같이 쓴다. 걷기 자세가 없거나 움직임 줄이기면 걷지 않는다.
    private func startMeal(_ meal: PetMeal, modelID: String, reduced: Bool) {
        endMeal()
        // 앉는 중(걷다 멈춘 직후)에 받으면 이어 주기를 끝까지 둔다. 전에는 여기서 한 프레임에 끝내 앉은 모습으로 툭 바뀌었다.
        // 먹이 자리는 이어 주기가 끝난 자리(worldBounds(settled:))로 측정한다.
        putAwayLaptop(animated: false)
        guard modelID != "egg", let model = FoodModel.all.first(where: { $0.id == meal.model ?? PetFood.find(meal.food)?.model }) else {
            onMealEnd?(meal.id, 0)
            return
        }
        mealID = meal.id
        // 먹이 연출은 방향을 직접 정하므로 돌려 본 각도를 버린다.
        dropSpin()
        // 걷지 않는 화면(관리 창, 메뉴 막대)은 늘 오른쪽을 보고 앉으므로 음식도 오른쪽에 둔다. 바탕화면이 고른 쪽(meal.side)이 왼쪽이면
        // 왼쪽으로 돌아섰다가 다 먹고 다시 오른쪽으로 통째로 돌아앉았다(EOLLA-308).
        let side: CGFloat = roams ? (meal.side < 0 ? -1 : 1) : (facing < 0 ? -1 : 1)
        // 먹이 위치를 측정하는 임시 자세가 끝난 뒤, 실제로 화면에 보였던 자세에서 앉는다. 보였던 자세는 모델을 바꾸기 전에 잡아 둔다.
        let source = canMorph(into: modelID) ? captureMorph() : nil
        show(modelID, captured: source)
        // 음식 크기는 펫 키에 맞춘다. 성체 기준 1.35배(머리 절반 정도), 아기는 그 절반 남짓.
        let sitting = seatBounds()
        let k = 1.35 * min(1, max(0.55, (sitting.maxY - sitting.minY) / 20))
        let walkID = modelID + "-walk"
        let walkModel = roams && !reduced ? Self.model(walkID) : nil
        let walkYaw = walkModel.map { side * CGFloat($0.yaw) }
        var bounds = sitting
        // 새는 부리 끝이 떨어지는 자리에 음식을 놓는다. 몸 앞 끝에서 떼어 놓으면 걷는 각도나 그때 둘러보던 각도에 따라 부리가 음식에 닿지 않고 빈 바닥을 쪼았다.
        // 움직임 줄이기에서는 쪼지 않으므로 다른 종족처럼 몸 앞에 떼어 놓는다.
        let peck = keyHops && !reduced ? peckReach(turned: abs(walkYaw ?? modelYaw + 0.45)) : nil
        // 올빼미는 접시나 그릇에 담기지 않은 먹이를 통째로 물어 올려 삼킨다(stepGulp).
        let drink = PetFood.find(meal.food)?.kind == .drink, whole = keyToddles && !drink && model.dish == nil
        // 몸 앞 끝(참새는 부리 끝)에서 음식 가운데까지(음식 배율 k 기준). 독수리는 단계마다 측정해 둔 거리다(tearing).
        // 올빼미는 얼굴이 넓어 몸 앞 끝이 부리보다 앞이라 가까이 둔다. 물어 올리는 먹이는 숙인 얼굴에 가리지 않을 만큼 뗀다.
        let gap: CGFloat = keyStruts && !reduced ? tearing.near : keyToddles && !reduced ? (whole ? 0.6 : 0.1) : peck == nil ? 2.6 : 1
        var distance: CGFloat = 0
        // 음식을 떨어뜨리기 전에 바탕화면 창을 먹이 쪽으로 먼저 옮길 거리(장면 단위, EOLLA-307). 창이 없거나 걷지 않으면 nil이다.
        var lead: CGFloat?
        if let walkModel, let walkYaw {
            if mealProbe?.id != walkID {
                let facing = SCNNode(), torso = SCNNode()
                facing.addChildNode(torso)
                mealProbe = (walkID, facing, torso, assemble(walkModel, on: torso))
            }
            if let probe = mealProbe {
                probe.turn.eulerAngles = SCNVector3(0.22, walkYaw, 0)
                probe.turn.scale = SCNVector3(mirrors ? side : 1, 1, 1)
                // 부모가 없는 측정 노드의 좌표를 장면 좌표로 쓴다.
                bounds = Self.bounds(of: probe.parts, relativeTo: nil)
            }
            // 창을 옮길 수 없는 장면(확인용 렌더링)에서는 창 밖으로 나가지 않는 만큼만 멀리 둔다(멀어야 6칸).
            let aspect = view.map { $0.bounds.width / max(1, $0.bounds.height) } ?? 1.2
            let edge = (camera.camera?.orthographicScale ?? 18) * aspect
            let reach = peck ?? (side > 0 ? bounds.maxX : -bounds.minX)
            // 갈매기는 몸을 숙이면 부리가 닿는 곳에 음식을 둔다(biteReach).
            let fits = gull.map { edge - CGFloat($0.biteReach) * sin(abs(walkYaw)) - 2.9 * k } ?? edge - reach - (gap + 2.6) * k
            distance = max(3, min(Self.mealDistance, fits))
            // 바탕화면에서는 6칸에 놓고, 지금 창 안에 다 들어가지 않으면(어른은 3칸 남짓까지 들어간다) 떨어뜨리기 전에 창을 그만큼 먼저 옮긴다(EOLLA-307).
            // 바탕화면 창이 화면 끝이나 놓아 둔 자리 둘레에 막혀 다 따라가지 못하면, 끝날 때 펫이 그만큼 튄다. 창이 갈 수 있는 만큼만 걷는다(EOLLA-288).
            if let interaction = (view as? PetSCNView)?.interaction, let view, view.bounds.height > 0 {
                let perPoint = (camera.camera?.orthographicScale ?? 18) * 2 / view.bounds.height
                distance = min(Self.mealDistance, interaction.mealRoom(side: side) * perPoint)
                lead = min(distance, max(0, distance - fits))
            }
        }
        // 걷다가 또는 자다가 받으면 돌아다니다 앉을 때처럼 짧게 앉는다(EOLLA-304).
        if let source { beginMorph(from: source, id: modelID) }
        // 하던 버릇과 기지개는 그만두고, 하던 자세(쓰다듬기, 버릇, 시선, 맥북)에서 0.2초에 걸쳐 앉은 자세로 돌아온다.
        // 전에는 한 프레임에 0으로 돌아가 고개와 팔이 툭 튀었다(EOLLA-304).
        endQuirk()
        if stretchAt != nil, stretchCut == nil, mealWake == nil { stretchCut = CACurrentMediaTime() }
        if reduced { resetPose() } else { restPose(over: 0.2) }
        // 자다가 받으면 눈을 감고 고개를 떨군 채로 음식이 떨어진다. 바로 꼿꼿이 앉아 먹으면 벌떡 일어난 것처럼 어색했다(2026-11-22, 사용자 점검).
        // 몸은 깰 때까지 웅크린다(mealCrouch, stepRest).
        let wake = reduced ? nil : mealWake
        mealCrouch = wake != nil
        shutForMeal(wake != nil)
        if wake != nil {
            parts["head"]?.removeAction(forKey: "rest")
            if gull == nil { parts["head"]?.eulerAngles.x = dozeBow }
        }
        let front = peck.map { side * $0 } ?? (side > 0 ? bounds.maxX : bounds.minX)
        let node = SCNNode()
        node.addChildNode(model.node())
        node.scale = SCNVector3(k, k, k)
        node.eulerAngles = SCNVector3(0.22, side > 0 ? -0.5 : 0.5, 0)
        // 물그릇도 간식과 같은 자리에 떨어진다. 혀로 마시게 했을 때(EOLLA-280)는 걸어간 뒤 입 아래에 바로 떨어져
        // 앉아 있는 펫의 앞발과 꼬리에 겹쳤고, 간식 자리로 옮기고 더 걷게 했을 때(EOLLA-305)는 처음 모습이 낫다는 의견이었다(EOLLA-306).
        var foodX = front + side * (distance + gap * k)
        node.position = SCNVector3(foodX, bounds.floor.y, bounds.floor.z + 2)
        if let gull {
            // 갈매기가 다 걸어가 고개를 숙이면 부리 끝이 닿는 자리에 둔다.
            let spot = Self.mealSpot(bite: CGFloat(gull.biteReach), angle: abs(walkYaw ?? modelYaw + 0.45))
            foodX = side * (spot.point.x + distance + 0.3 * k)
            node.position = SCNVector3(foodX, spot.point.y, spot.point.z - 0.6 * k)
            mealFloor = spot.floor
        }
        food = node
        // 창을 먼저 옮기면 다 옮긴 뒤에 떨어뜨린다. 창은 보이지 않고 펫은 바탕화면 제자리에 있어, 음식이 조금 늦게 떨어지는 것만 다르다.
        // 한 번에 옮기면 창 이동과 장면이 같은 화면 갱신에 들어가지 않을 때 펫이 한 프레임 튀므로(EOLLA-288) 나눠서 옮긴다.
        // 초당 10칸으로 옮기되 0.3초에서 0.6초 안에 끝낸다. 음식이 늦게 떨어질수록 누른 것이 안 먹힌 것처럼 보인다.
        // 옮길 거리가 없어도 바탕화면이면 같은 계산으로 놓는다. 창의 소수 자리(walkNudge)를 빼고 놓으면 걷기 시작할 때 음식이 0.4pt 움직였다.
        let leadTime = (lead ?? 0) > 0 ? min(0.6, max(0.3, Double(lead ?? 0) / 10)) : 0
        if let lead { mealLead = (CACurrentMediaTime(), leadTime, side * lead, foodX) }
        if leadTime == 0 { dropFood(node, reduced: reduced) }
        mealTask = Task { @MainActor [weak self] in
            guard let self else { return }
            let pause = { (seconds: Double) in await self.mealContinues(after: seconds, id: meal.id) }
            if leadTime > 0 {
                guard await pause(leadTime) else { return }
                self.dropFood(node, reduced: reduced)
            }
            if let wake {
                // 깨어나기: 잠시 뒤 눈을 뜨고 고개를 든다. 푹 자던 중이면 기지개까지 켜고, 졸던 중이면 짧게 넘어간다.
                guard await pause(wake == .asleep ? 0.6 : 0.3) else { return }
                self.shutForMeal(false)
                // 갈매기의 고개는 PetGull이 든다.
                if self.gull == nil {
                    let lift = SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.3)
                    lift.timingMode = .easeOut
                    self.play(self.parts["head"], lift)
                }
                self.mealCrouch = false
                if wake == .asleep { self.playStretch() }
                guard await pause(wake == .asleep ? 1.3 : 0.3) else { return }
            }
            if reduced {
                guard await pause(0.3) else { return }
            } else {
                // 음식이 반대쪽이면 돌아서기 전에 앉은 꼬리부터 몸 뒤로 넘긴다. 돌아갈 각도(mealFacing)를 알려 두면 프레임 구동이 넘긴다(mirrorForYaw).
                // 몸은 아래 동작이 돌리므로 꼬리를 다 넘길 때까지 붙잡아 둘 수 없다. 같이 시작하면 덜 넘긴 꼬리가 정면에서 반대쪽으로 튀었다.
                guard await pause(0.55 - Double(Self.tuckIn)) else { return }
                self.mealFacing = side * (self.modelYaw + 0.45)
                guard await pause(Double(Self.tuckIn)) else { return }
            }
            if !reduced {
                // 알아보기: 음식 쪽으로 고개와 몸을 돌리고 반가워 살짝 들썩인다. 어느 쪽을 보고 있었든 음식이 놓인 쪽으로 돌아선다.
                let hop = SCNAction.moveBy(x: 0, y: 0.9, z: 0, duration: 0.12)
                hop.timingMode = .easeOut
                // 고개는 먹이 쪽(화면에서 side 쪽)으로 0.35라디안 돌린다. 프레임 구동이 거울상에 맞춰 넣는다(mealGlance).
                // 얼굴이 납작한 올빼미는 그만큼 돌리면 옆모습만 남아 조금만 돌린다.
                if let head = self.parts["head"] {
                    let e = head.eulerAngles
                    self.mealGlance = (CACurrentMediaTime(), SCNVector3(e.x, e.y * self.mirrorSide, e.z * self.mirrorSide), side * (self.keyToddles ? 0.05 : 0.35))
                }
                // 거울상은 mirrorForYaw가 정면을 지날 때 바꾼다. 여기서 바로 뒤집으면 한 프레임 뒤집혔다 돌아왔다.
                // 갈매기는 목을 쑥 빼고 갸웃하며, 발을 동동 구르며 돌아선다.
                let face = SCNAction.rotateTo(x: 0.22, y: side * (self.modelYaw + 0.45), z: 0, duration: self.gull == nil ? 0.3 : 0.5)
                face.timingMode = .easeInEaseOut
                self.play(self.turn, face)
                if self.gull == nil { self.play(self.body, .sequence([.wait(duration: 0.2), hop, hop.reversed()])) } else { self.mealAct = ("notice", CACurrentMediaTime(), 0) }
                guard await pause(0.75) else { return }
            }
            if let walkYaw {
                // 일어나 음식까지 걸어간다. 멀수록 오래 걷는다. 처음 모습대로 걷기 모델로 바로 바꿔 걷는 방향을 보고 일정한 빠르기로 간다(EOLLA-306).
                // 자세 이어 주기로 일어서고 출발과 도착에서 속도를 줄였을 때(EOLLA-301)는 먹이 장면이 늘어져 처음 모습이 낫다는 의견이었다.
                self.turn.removeAllActions()
                self.mealFacing = nil
                self.mealGlance = nil
                self.show(walkID)
                // 새는 앉은 몸 그대로 뛰거나 걸어가므로 몸을 돌려 놓지 않고 가면서 돌린다(tick). 바로 돌리면 한 프레임에 휙 돌았다.
                if !self.keyFlies {
                    self.turn.eulerAngles.y = walkYaw
                    self.yaw = walkYaw
                    self.mirrorForYaw()
                }
                // 걸음은 돌아다닐 때와 같은 프레임 구동이 그린다. 예전에는 따로 만든 걸음(walkCycle)을 틀어서
                // 돌아다닐 때와 걸음새가 달랐고, 헤엄치는 바다거북도 먹이 앞에서는 다리로 걸었다.
                self.walkSide = side
                self.running = false
                self.mealWalking = true
                self.resetPose()
                let time = Double(distance) / 5.5
                self.mealWalk = (CACurrentMediaTime(), time, side * distance, foodX)
                guard await pause(time) else { return }
                self.stepMealWalk(.infinity, interaction: (self.view as? PetSCNView)?.interaction)
                self.mealWalking = false
                // 걷다 멈춘 다리와 꼬리, 떠 있던 몸(헤엄치는 바다거북, 통통 튀던 강아지)은 처음처럼 0.12초에 내려놓으며 바로 먹는다.
                // resetPose만 하면 걸음 도중의 다리가 한 프레임에 펴졌다. 몸 높이는 resetPose 전에 읽는다(EOLLA-269, restPose).
                // 고개는 곧바로 먹는 동작이 숙이므로 내려놓기에서 뺀다. 두 동작이 같이 돌면 서로 각도를 덮어쓴다.
                self.restPose(over: 0.12)
                self.parts["head"]?.removeAction(forKey: "rest")
            } else if !reduced {
                // 걸어갈 수 없는 화면(관리 창, 메뉴 막대)에서는 음식 쪽으로 몸을 기울여 다가간다.
                self.mealGlance = nil
                if self.gull == nil { self.play(self.parts["head"], .rotateTo(x: 0, y: 0, z: 0, duration: 0.2)) }
                guard await pause(0.25) else { return }
            }
            if reduced {
                // 움직임 줄이기: 눈을 감았다 뜨는 것만으로 먹은 것을 알린다.
                self.shutForMeal(meal.reaction != .full)
                guard await pause(0.8) else { return }
                self.endMeal(sitting: true)
                return
            }
            if self.gull != nil {
                await self.gullEats(meal, model: model, food: node, scale: k, drink: drink)
                return
            }
            let head = self.parts["head"]
            if meal.reaction == .full {
                // 배부름: 음식 냄새를 한 번 맡고 고개를 돌린다(또는 배가 볼록). 음식은 먹지 않고 사라진다.
                self.play(head, .sequence([.rotateTo(x: 0.2, y: 0, z: 0, duration: 0.2), .rotateTo(x: 0, y: 0, z: 0, duration: 0.2)]))
                guard await pause(0.45) else { return }
                if meal.variant == 0 {
                    // 올빼미는 뒤통수가 보일 만큼 고개를 돌려 버린다.
                    let owl = self.keyToddles
                    self.play(head, .sequence([.rotateTo(x: -0.05, y: owl ? 1.7 : 0.7, z: 0, duration: owl ? 0.35 : 0.25), .wait(duration: owl ? 0.65 : 0.8), .rotateTo(x: 0, y: 0, z: 0, duration: owl ? 0.38 : 0.3)]))
                } else {
                    let puff = SCNAction.scale(to: 1.07, duration: 0.18)
                    puff.timingMode = .easeOut
                    self.play(self.body, .sequence([puff, .scale(to: 1, duration: 0.18), puff, .scale(to: 1, duration: 0.25)]))
                }
                self.shutForMeal(true)
                node.runThenRemove(.sequence([.wait(duration: 0.5), .scale(to: 0.01, duration: 0.35)]))
                guard await pause(1.4) else { return }
                self.endMeal(sitting: true)
                return
            }
            // 먹기: 간식은 크게 두 입, 물은 고개를 작게 세 번 숙여 마신다. 간식은 한 입마다 줄어든다.
            // 물을 혀로 핥게 했던 것(EOLLA-280)은 처음 모습이 낫다는 의견으로 뺐다(EOLLA-306).
            // 새는 부리가 바닥에 닿게 몸을 숙인 채 먹는다. 참새는 간식을 콕콕콕콕 네 번 쪼고, 독수리는 키가 커서 깊이 숙여 크게 두 번 뜯는다. 물은 다른 종족처럼 세 번 숙여 마신다.
            // 올빼미는 쪼지 않고 통째로 물어 올려 고개를 젖히며 꿀꺽꿀꺽 삼킨다(stepGulp). 그릇에 담긴 퓨레는 다른 종족처럼 크게 두 입에 먹는다.
            let beak = self.keyFlies, grand = self.keyStruts, owl = self.keyToddles, tall = self.headHeight
            if whole {
                self.startGulp(node, size: k)
                guard await pause(Self.gulpLength) else { return }
                self.gulp = nil
            }
            let bites = whole ? 0 : drink ? 3 : self.keyHops ? 4 : 2
            let dip: CGFloat = grand ? 0.42 : owl ? 0.26 + 0.12 * tall : beak ? self.peckDip : drink ? 0.3 : 0.42
            let pace = drink ? (grand ? 0.17 : 0.13) : grand ? 0.22 : self.keyHops ? 0.09 : 0.2
            if beak, !whole {
                self.bow(to: grand ? self.tearing.lean : owl ? 0.26 + 0.1 * tall : self.peckBow, over: grand ? 0.38 : 0.2)
                guard await pause(grand ? 0.32 : 0.16) else { return }
            }
            for bite in 0..<bites {
                self.play(head, .sequence([.rotateTo(x: dip, y: 0, z: 0, duration: pace), .rotateTo(x: 0, y: 0, z: 0, duration: pace)]))
                guard await pause(pace * 2 + 0.06) else { return }
                // 한 입마다 조금씩 줄어 마지막 한 입 전에 62%가 남고, 마지막에 사라진다.
                if !drink { self.play(node, .scale(to: k * (bite == bites - 1 ? 0.01 : 1 - 0.38 * CGFloat(bite + 1) / CGFloat(bites - 1)), duration: 0.12)) }
            }
            if beak, !whole { self.bow(to: 0, over: grand ? 0.35 : 0.15) }
            node.runThenRemove(.scale(to: 0.01, duration: drink ? 0.3 : 0.1))
            self.food = nil
            guard await pause(0.15) else { return }
            if grand {
                // 독수리는 턱을 들어 꿀꺽 삼킨다.
                self.play(head, .sequence([.rotateTo(x: -0.3, y: 0, z: 0, duration: 0.25), .wait(duration: 0.2), .rotateTo(x: 0, y: 0, z: 0, duration: 0.25)]))
                guard await pause(0.7) else { return }
            }
            // 반응이 끝나면 바로 앉는다. 전에는 반응 길이와 상관없이 1.1초를 기다려, 짧은 반응 뒤 펫이 0.3초쯤 완전히 멈춰 끊긴 것처럼 보였다(EOLLA-287).
            // 다 먹으면 먼저 눈을 감고 고개를 갸웃하며 음미한다(EOLLA-308). 전에는 보통 간식의 반에서만 나왔고 좋아하는 간식에서는 나오지 않아,
            // 간식이 둘뿐인 강아지는 거의 볼 수 없었다. 좋아하는 간식은 음미한 뒤 폴짝 뛰거나 꼬리를 흔든다.
            // 독수리는 갸웃하지 않고 턱을 든 채 눈만 지그시 감는다. 맛있다고 대놓고 티 내지 않는다.
            self.shutForMeal(true)
            self.play(head, .sequence([.rotateTo(x: grand ? -0.12 : 0, y: 0, z: grand ? 0 : 0.24, duration: 0.25), .wait(duration: 0.5), .rotateTo(x: 0, y: 0, z: 0, duration: 0.25)]))
            guard await pause(meal.reaction == .favorite ? 1.0 : 1.05) else { return }
            guard meal.reaction == .favorite else {
                self.endMeal(sitting: true)
                return
            }
            self.shutForMeal(false)
            let reaction: Double
            if meal.variant == 0 {
                // 좋아하는 음식: 폴짝 두 번 뛰고 반짝임이 퍼진다.
                // 참새와 올빼미는 뛰는 대신 제자리에서 퍼덕이며 떠오르고, 독수리는 두 날개를 활짝 편다.
                if grand {
                    self.playStretch()
                    reaction = 1.25
                } else if beak {
                    self.startFlutter()
                    reaction = self.flutter?.plan.length ?? 0
                } else {
                    let up = SCNAction.moveBy(x: 0, y: 1.3, z: 0, duration: 0.17)
                    up.timingMode = .easeOut
                    self.play(self.body, .sequence([up, up.reversed(), up, up.reversed()]))
                    reaction = 0.68
                }
                self.burstAround()
            } else {
                // 좋아하는 음식: 꼬리를 크게 흔들며 반짝임이 맴돈다. 독수리는 눈을 뜬 채다.
                self.shutForMeal(!grand)
                self.effects.twinkle(around: self.anchor(0.6), radius: self.halfWidth + 1.5, count: 7, size: 0.9)
                if grand {
                    // 독수리는 꼬리를 흔들지 않는다. 고개를 뒤로 젖혀 하늘을 보며 길게 한 번 운다.
                    self.play(head, .sequence([.rotateTo(x: -0.5, y: 0.2, z: 0, duration: 0.35), .wait(duration: 0.75), .rotateTo(x: 0, y: 0, z: 0, duration: 0.4)]))
                    reaction = 1.5
                } else if owl {
                    // 올빼미는 가슴을 부풀리고 고개를 숙이며 우우, 우우 두 번 운다.
                    for length in [0.5, 0.62] {
                        let swell = SCNAction.scale(to: 1.06, duration: 0.14)
                        swell.timingMode = .easeOut
                        self.play(self.body, .sequence([swell, .wait(duration: length - 0.3), .scale(to: 1, duration: 0.16)]), key: "hoot")
                        self.play(head, .sequence([.rotateTo(x: 0.12, y: 0, z: 0, duration: 0.14), .wait(duration: length - 0.3), .rotateTo(x: -0.04, y: 0, z: 0, duration: 0.16)]))
                        self.play(self.parts["tail"], .sequence([.rotateTo(x: 0.16, y: 0, z: 0, duration: 0.14), .wait(duration: length - 0.3), .rotateTo(x: 0, y: 0, z: 0, duration: 0.16)]))
                        self.singNote()
                        guard await pause(length + 0.1) else { return }
                    }
                    self.play(head, .rotateTo(x: 0, y: 0, z: 0, duration: 0.1))
                    reaction = 0.1
                } else if beak {
                    // 참새는 꼬리를 흔드는 대신 고개를 젖히며 세 번 지저귄다. 울 때마다 꼬리를 까딱 든다.
                    for _ in 0..<3 {
                        self.play(head, .sequence([.rotateTo(x: -0.1 - 0.1 * tall, y: 0, z: 0, duration: 0.1), .rotateTo(x: 0, y: 0, z: 0, duration: 0.14)]))
                        self.play(self.parts["tail"], .sequence([.rotateTo(x: 0.4, y: 0, z: 0, duration: 0.1), .rotateTo(x: 0, y: 0, z: 0, duration: 0.14)]))
                        self.singNote()
                        guard await pause(0.42) else { return }
                    }
                    reaction = 0.1
                } else {
                    self.play(self.parts["tail"], .repeat(.sequence([.rotateTo(x: 0, y: 0.45, z: 0, duration: 0.14), .rotateTo(x: 0, y: -0.45, z: 0, duration: 0.14)]), count: 3))
                    reaction = 0.84
                }
            }
            guard await pause(reaction + 0.05) else { return }
            self.endMeal(sitting: true)
        }
    }

    // MARK: 맥북 보기
    // 펫 바로 앞에 맥북이 퐁 나타나고 뚜껑이 열린다. 펫은 맥북 뒤에 앉아 화면을 보고, 보는 사람에게는 뚜껑 너머로 얼굴과 손이 보인다.
    // 펫 모델 안(turn)에 붙여 펫이 바라보는 쪽을 따라 함께 돈다. 크기는 펫 키에 맞춘다(키 20칸 기준 2.4배, 상한 없음. 머리가 커서 작으면 장난감처럼 보인다).
    // 키보드가 앞으로 내민 손 바로 아래에 오도록 팔 끝에 맞춰 놓는다. 팔이 없는 종족은 몸 앞 끝에 놓는다.
    // 맥북 앞에서 돌아 앉는 정도. 쉴 때 모델 각도(modelYaw)에 곱한다.
    private static let workTurn: CGFloat = 0.35
    // 독수리가 맥북 앞에서 돌아서는 각도(라디안). 앞을 보고 앉으면 뚜껑에 발이 가려, 옆으로 서서 자판을 밟는 발을 보인다.
    private static let treadTurn: CGFloat = 1
    // 맥북 너비(바닥판 6칸)를 머리 너비의 몇 배로 할지. 모든 종족이 같다(EOLLA-342).
    // 예전에는 몸 키로 정해서 종마다 머리 대비 0.85배(강아지)에서 1.48배(목도리도마뱀, 목도리까지 키로 잡힘)까지 들쭉날쭉했다.
    private static let laptopFit: CGFloat = 0.95
    // 얼굴이 낮은 종족(거북, 하프물범)의 맥북을 앞으로 미는 거리(맥북 배율 k 기준). 뚜껑이 눈을 덮지 않게 앞으로 놓는다.
    private static let shellPush: CGFloat = 3
    private static let harpPush: CGFloat = 2

    private func takeOutLaptop(reduced: Bool) {
        let item = PetLaptop()
        laptop = item
        laptopBody = key
        // 다음 프레임에 sitPose가 지금 자세에서 0.3초에 걸쳐 자판으로 옮긴다.
        workPosing = false
        updateFacing()
        workSide = facing >= 0 ? 1 : -1
        // 갈매기는 반듯이 선 자세로 자리를 정하고, 다 놓은 뒤 하던 자세로 돌아온다.
        if let gull { poseGull(PetGull.Pose(), gull.rig) }
        defer { if let gull { poseGull(gull.pose, gull.rig) } }
        // 새는 고개를 크게 돌리거나 몸을 숙이고 깃을 부풀리고 있을 때가 많다. 그 자세로 측정하면 맥북이 머리보다 커지고 부리에 겹쳐 놓인다. 바로 앉은 모습으로 측정하고 되돌린다.
        let posed = keyFlies && gull == nil ? ([bounce, body] + ["head", "armL", "armR", "legBL", "legBR"].compactMap { parts[$0] }).map { (node: $0, angles: $0.eulerAngles, scale: $0.scale, place: $0.position) } : []
        for (node, _, _, _) in posed {
            node.eulerAngles = SCNVector3Zero
            node.scale = SCNVector3(1, 1, 1)
        }
        if keyFlies, gull == nil {
            bounce.position = SCNVector3Zero
            body.position = SCNVector3Zero
            layPlaces(Places())
        }
        // 펫 모델 좌표에서의 앞 끝(z가 큰 쪽)과 바닥, 키.
        var points: [SCNVector3] = []
        // 새가 날개를 펴던 중에 꺼내도 편 날개는 넣지 않는다.
        for (name, node) in parts where !node.isHidden && !Self.wingParts.contains(name) {
            guard let (low, high) = node.geometry?.boundingBox else { continue }
            for x in [low.x, high.x] { for y in [low.y, high.y] { for z in [low.z, high.z] { points.append(settledPoint(SCNVector3(x, y, z), of: node)) } } }
        }
        let ys = points.map(\.y), zs = points.map(\.z), xs = points.map(\.x)
        let floor = ys.min() ?? 0
        // 크기는 머리 너비에 맞춘다(laptopFit). 머리가 없으면 몸 너비의 절반을 머리로 본다.
        var headXs: [CGFloat] = []
        if let head = parts["head"], let (low, high) = head.geometry?.boundingBox {
            for x in [low.x, high.x] { for y in [low.y, high.y] { for z in [low.z, high.z] { headXs.append(settledPoint(SCNVector3(x, y, z), of: head).x) } } }
        }
        // 독수리는 어깨가 넓고 머리가 작아, 머리에 맞추면 맥북이 한쪽 발 앞에 놓인 장난감처럼 보였다. 접은 날개까지 넣은 어깨너비의 3분의 2에 맞춘다.
        // 날개를 펴던 중에는 접은 날개가 숨어 있으므로 장면이 아니라 모델에서 측정한다.
        let shoulder = keyStruts ? Self.model(key)?.cells.filter { $0.part == "armR" }.map { CGFloat($0.p[0] + $0.s[0] / 2) }.max() : nil
        let headWidth = shoulder.map { $0 * 1.32 } ?? (headXs.isEmpty ? ((xs.max() ?? 10) - (xs.min() ?? 0)) / 2 : (headXs.max() ?? 0) - (headXs.min() ?? 0))
        var k = Self.laptopFit * headWidth / 6
        // 독수리는 맥북 위에 올라선다. 두 발이 다 올라가는 깊이보다 작지 않게 한다. toe는 발끝의 앞뒤 자리다.
        var toe: CGFloat?
        if keyStruts, let foot = parts["legBR"], let base = basePositions["legBR"], let (low, high) = foot.geometry?.boundingBox {
            toe = CGFloat(base.z) + CGFloat(high.z)
            k = max(k, (CGFloat(high.z) - CGFloat(low.z) + 0.3) / 4)
        }
        // 헤엄치는 종족(바다거북)은 머리가 앞 지느러미보다 훨씬 앞으로 나와 있어 손 앞에 두면 맥북이 머리 밑에 깔린다.
        // 머리 바로 앞에 놓고, 지느러미는 옆에서 파닥이며 친다(workPose). 처음엔 작게 두었는데 너무 작아 보인다는 사용자 의견으로 키웠다(2026-11-14).
        let swimmer = keySwims
        // 거북과 하프물범은 얼굴이 낮아 화면 뚜껑이 얼굴을 덮었다. 처음엔 거북 뚜껑을 뒤로 눕혔는데 위에서 보면 판처럼 보였다(EOLLA-342).
        // 뚜껑은 다른 종과 같은 각도로 세우고, 눈이 보이도록 앞으로 더 민다. 볼과 입은 조금 가려져도 된다(사용자 결정, 2026-12-18).
        let shelled = key.hasPrefix("turtle-")
        let push = shelled ? Self.shellPush : keyLies ? Self.harpPush : keyFlies ? (keyToddles ? 3.2 : 1.5) * (1 - headHeight) : 0
        var hands: [SCNVector3] = []
        for name in ["armL", "armR"] {
            guard let arm = parts[name], let (low, high) = arm.geometry?.boundingBox else { continue }
            for x in [low.x, high.x] { for y in [low.y, high.y] { for z in [low.z, high.z] { hands.append(settledPoint(SCNVector3(x, y, z), of: arm)) } } }
        }
        for (node, angles, scale, place) in posed {
            node.eulerAngles = angles
            node.scale = scale
            node.position = place
        }
        // 새는 날개가 몸 옆에 붙어 있어 손 앞에 두면 맥북이 가슴에 묻힌다. 참새와 올빼미는 부리 바로 앞에 놓고 부리로 쫀다(workPose). 독수리 자리는 아래에서 따로 정한다.
        let reach = (swimmer || keyFlies ? (zs.max() ?? 0) + 1.6 * k : hands.isEmpty ? (zs.max() ?? 0) - 2 : (hands.map(\.z).max() ?? 0) + 2.4) + push * k
        let node = item.node
        // 맥북은 펫이 -x에서 +x를 본다고 두고 만들었다. 펫 모델은 +z를 보므로 돌려서 화면이 펫을 보게 한다.
        node.eulerAngles = SCNVector3(0, -CGFloat.pi / 2, 0)
        let centerX = swimmer || keyFlies ? 0 : hands.isEmpty ? ((xs.min() ?? 0) + (xs.max() ?? 0)) / 2 : ((hands.map(\.x).min() ?? 0) + (hands.map(\.x).max() ?? 0)) / 2
        node.position = SCNVector3(centerX, floor, reach - 0.6 * k)
        if let toe, let hip = basePositions["legBR"], let neck = basePositions["head"] {
            // 발 앞에 놓았다가, 뛰어오른 사이 발밑으로 옮긴다. 발가락이 자판 위에 오고 뚜껑은 발끝 바로 앞에 선다.
            if poseBody !== body { tread = PetTread() }
            tread.takeOut(PetTread.Build(leg: max(1, CGFloat(hip.y)), x: abs(CGFloat(hip.x)), z: CGFloat(hip.z), neck: CGFloat(neck.y)),
                          far: toe + 0.6 + 2 * k, near: toe + 0.25 - 2 * k, top: 0.62 * k)
            if reduced { tread.settle() }
            treadGaze = parts["head"]?.eulerAngles ?? SCNVector3Zero
            node.position = SCNVector3(0, floor, tread.place)
            boost(1.6)
        }
        if swimmer || shelled {
            // 거북(육지거북 포함)과 물범의 맥북은 머리 앞 멀리 놓여서, 펫이 비스듬히 앉은 만큼 얼굴 옆으로 밀리고 비틀려 보였다.
            // 맥북 앞에서 앉는 각도(workTurn)를 기준으로 몸의 좌우 회전만 빼서, 얼굴 바로 앞에 화면 정면을 보게 놓는다.
            // 앞 숙임은 몸과 같게 둔다. 거울상(scale.x = -1) 안에서는 y, z 회전 부호가 바뀐다.
            let settled = SCNNode(), level = SCNNode()
            settled.eulerAngles = SCNVector3(turn.eulerAngles.x, workSide * modelYaw * Self.workTurn, turn.eulerAngles.z)
            level.eulerAngles = SCNVector3(turn.eulerAngles.x, 0, turn.eulerAngles.z)
            var q = settled.simdOrientation.inverse * level.simdOrientation
            let m = mirrors ? Float(workSide) : 1
            q = simd_quatf(ix: q.imag.x, iy: q.imag.y * m, iz: q.imag.z * m, r: q.real)
            node.simdOrientation = q * node.simdOrientation
            let front = zs.max() ?? 0
            let ahead = q.act(SIMD3<Float>(0, 0, Float(reach - 0.6 * k - front)))
            node.position = SCNVector3(centerX + CGFloat(ahead.x), floor, front + CGFloat(ahead.z))
        }
        if let gull {
            // 몸을 숙이면 부리가 편하게 닿는 곳에 자판을 둔다.
            let keys = max((zs.max() ?? 0) + 1.2 * k, CGFloat(gull.rig.desk(Float(floor + 0.66 * k))))
            node.position = SCNVector3(0, floor, keys - 0.65 * k)
            desk = SIMD2(Float(floor + 0.66 * k), Float(keys))
        }
        turn.addChildNode(node)
        if reduced {
            node.scale = SCNVector3(k, k, k)
            item.lid.eulerAngles.z = PetLaptop.open
            item.light.light?.intensity = PetLaptop.glow
            return
        }
        node.scale = SCNVector3(0.01, 0.01, 0.01)
        item.lid.eulerAngles.z = PetLaptop.closed
        let pop = SCNAction.scale(to: k * 1.12, duration: 0.18)
        pop.timingMode = .easeOut
        node.runAction(.sequence([pop, .scale(to: k, duration: 0.1)]))
        let lift = SCNAction.rotateTo(x: 0, y: 0, z: PetLaptop.open, duration: 0.4)
        lift.timingMode = .easeOut
        item.lid.runAction(.sequence([.wait(duration: 0.3), lift]))
        item.light.runAction(.sequence([.wait(duration: 0.45), .customAction(duration: 0.4) { node, elapsed in node.light?.intensity = PetLaptop.glow * elapsed / 0.4 }]))
        effects.twinkle(around: node.convertPosition(SCNVector3(0, 3, 0), to: scene.rootNode), radius: Float(3 * k), count: 4, size: 0.6)
    }

    // 부위의 점을 펫 모델(turn) 좌표로 옮긴다. 앉는 중인 부위는 관절(beginMorph)이 아직 걷던 자리로 옮겨 두고 있으므로
    // 관절을 빼고 앉은 뒤의 자리로 잰다. 걷다 멈추는 순간 맥북을 꺼내면 걷던 앞발 앞에 맥북이 놓여,
    // 앉고 나면 앞발이 맥북 앞으로 튀어나왔다(EOLLA-294).
    private func settledPoint(_ point: SCNVector3, of node: SCNNode) -> SCNVector3 {
        guard !morphTracks.isEmpty else { return node.convertPosition(point, to: turn) }
        let p = settledTransform(of: node, to: turn) * SIMD4<Float>(Float(point.x), Float(point.y), Float(point.z), 1)
        return SCNVector3(CGFloat(p.x), CGFloat(p.y), CGFloat(p.z))
    }

    // 들어 올리면 열린 맥북을 놓친다. 현재 보이는 변환을 보존한 채 몸에서 분리한다.
    private func dropLaptop(animated: Bool) {
        guard let item = laptop else { return }
        laptop = nil
        liveWork = nil
        tread = PetTread()
        resetWorkPose()
        let node = item.node
        let world = node.presentation.worldTransform
        let lidTransform = item.lid.presentation.transform
        node.removeAllActions()
        item.lid.removeAllActions()
        node.removeFromParentNode()
        guard animated else { return }
        scene.rootNode.addChildNode(node)
        node.transform = world
        item.lid.transform = lidTransform
        dimScreen(of: item)
        let fall = SCNAction.moveBy(x: 0, y: -24, z: 0, duration: 0.45)
        fall.timingMode = .easeIn
        let tumble = SCNAction.rotateBy(x: 0.35, y: 0, z: 0.25, duration: 0.45)
        node.runThenRemove(.group([fall, tumble, .sequence([.wait(duration: 0.28), .fadeOut(duration: 0.17)])]))
    }

    // 뚜껑을 닫고 쏙 줄어들며 사라진다.
    private func putAwayLaptop(animated: Bool) {
        guard let item = laptop else { return }
        laptop = nil
        liveWork = nil
        resetWorkPose()
        guard animated else { item.node.removeFromParentNode(); tread = PetTread(); return }
        // 여는 중에 넣으면 여는 동작이 남아, 닫히던 뚜껑이 한 프레임에 도로 열렸다.
        item.lid.removeAllActions()
        dimScreen(of: item)
        if tread.active { shoveLaptop(item); return }
        let close = SCNAction.rotateTo(x: 0, y: 0, z: PetLaptop.closed, duration: 0.25)
        close.timingMode = .easeIn
        item.lid.runAction(close)
        item.node.runThenRemove(.sequence([.wait(duration: 0.35), .scale(to: 0.01, duration: 0.2)]))
    }

    // 얼굴을 비추던 화면빛을 뚜껑이 닫히는 동안 함께 끈다. 한 프레임에 끄면 얼굴이 툭 어두워졌다.
    // 꺼낸 지 얼마 안 되어 빛이 켜지던 중이면 켜던 동작부터 멈춘다. 그대로 두면 끈 빛이 다시 켜졌다.
    private func dimScreen(of item: PetLaptop) {
        let from = item.light.light?.intensity ?? 0
        item.light.removeAllActions()
        item.light.runAction(.customAction(duration: 0.25) { node, elapsed in node.light?.intensity = from * (1 - elapsed / 0.25) })
    }

    // 몸이 바뀌어 다시 꺼낼 맥북을 그 자리에서 줄여 없앤다.
    private func replaceLaptop() {
        guard let item = laptop else { return }
        laptop = nil
        tread = PetTread()
        item.light.removeAllActions()
        item.light.light?.intensity = 0
        guard driving else { item.node.removeFromParentNode(); return }
        item.node.removeAllActions()
        item.node.runThenRemove(.scale(to: 0.01, duration: 0.16))
    }

    // 독수리는 밟고 섰던 맥북을 발로 밀어내고 내려선다. 밀려난 맥북은 거기서 뚜껑을 닫고 사라진다.
    // 돌아서는 몸을 따라 돌지 않게 장면 기준으로 옮겨 둔다.
    private func shoveLaptop(_ item: PetLaptop) {
        let node = item.node, world = node.worldTransform
        let ahead = turn.convertVector(SCNVector3(0, 0, tread.far - tread.place), to: scene.rootNode)
        tread.putAway()
        // 나타나던 중이면 거기서 멈췄다가 닫는다. 뚜껑과 화면빛은 putAwayLaptop이 먼저 멈췄다.
        node.removeAllActions()
        node.removeFromParentNode()
        scene.rootNode.addChildNode(node)
        node.transform = world
        let shove = SCNAction.moveBy(x: ahead.x, y: ahead.y, z: ahead.z, duration: 0.26)
        shove.timingMode = .easeOut
        let close = SCNAction.rotateTo(x: 0, y: 0, z: PetLaptop.closed, duration: 0.2)
        close.timingMode = .easeIn
        item.lid.runAction(.sequence([.wait(duration: 0.32), close]))
        node.runThenRemove(.sequence([.wait(duration: 0.1), shove, .wait(duration: 0.24), .scale(to: 0.01, duration: 0.18)]))
        boost(1.1)
    }

    private func resetWorkPose() {
        // 빨리 쪼거나 밟느라 들썩이던 몸과 퍼덕이던 날개는 carryPose가 거둔다.
        splicing = keyFlies
        // 프레임 구동으로 앉은 몸은 sitPose가 치던 손과 고개를 바탕 자세로 옮긴다. 먹이를 받을 때는 restPose가 내린다.
        // 전에는 여기서 0으로 되돌려 맥북을 넣는 순간 손과 고개가 한 프레임에 툭 내려왔다(EOLLA-304).
        guard gull == nil, !driving || key == "egg" || keyIsWalk || keyIsSleep else { return }
        for name in ["armL", "armR", "head"] { parts[name]?.eulerAngles = SCNVector3Zero }
        body.position.y = 0
        parts["eyesClosed"]?.isHidden = true
    }

    // 같이 일하는 자세(프레임 구동). 부위 이름만 쓰므로 모든 종족이 같이 쓴다. 팔이 없으면 고개만 까딱인다.
    // 1. 따라 치기: 두 손을 번갈아 톡톡, 고개는 화면을 보며 박자에 맞춰 살짝 끄덕. 참새와 올빼미는 부리로 쪼고 독수리는 올라서서 두 발로 밟는다
    // 2. 빨리 치기: 손이 빨라지고 몸이 통통 튄다
    // 3. 생각: 손을 내리고 고개를 갸웃
    // 4. 기지개: 두 팔을 번쩍 들고 눈을 감는다
    // 바다거북이 자판을 칠 때 앞 지느러미를 앞쪽 안으로 모으는 각도(라디안). 0이면 헤엄칠 때처럼 옆으로 펼친다.
    // 앞으로 60도쯤 접으면(-1.05) 지느러미 끝이 카메라 쪽을 향해 정면에서 잘린 토막처럼 보였다(사용자 의견, EOLLA-342).
    private static let flipperFold: CGFloat = 0
    // 물범이 자판을 칠 때 앞지느러미 각도(라디안): 가슴 앞으로 내밀고(reach), 판을 자판 쪽으로 비틀고(twist), 안쪽으로 모은다(fold).
    // 안쪽 아래로만 접으면 큰 지느러미(바다코끼리)가 맥북 양옆 아래로 V자로 삐져나와 어색했다(사용자 의견, 2026-12-17).
    private static let sealFold: CGFloat = 1.1
    private static let sealReach: CGFloat = -0.85
    private static let sealTwist: CGFloat = 0.5

    // 맥북 앞 자세(치기, 빨리, 생각). 고개와 앞발의 각도, 몸이 통통 튀는 높이, 꼬리 흔들림, 새가 몸을 숙이는 각도(bow)를 돌려주고 sitPose가 부위에 넣는다.
    // 쓰다듬는 동안에는 손을 얹고 고개를 기울인 자세(petted)를 세기(pet)로 섞는다. 이어 줄 자세(workSwitch)보다 먼저 섞는다.
    // 이어 준 다음에 섞으면 쓰다듬기가 시작되고 끝나는 도중에 맥북을 꺼낼 때 보이던 고개와 앞발이 한 프레임에 튀었다.
    // 자세는 그때그때 바로 정하고, 바뀌면(치기, 빨리, 생각 사이) 그때 보이던 자세에서 0.2초에 걸쳐 섞어 옮긴다(workSwitch).
    // 치는 손은 빠른 박자도 그대로 보이게 직접 넣으므로, 전에는 생각하다 다시 칠 때 앞발이 한 프레임에 0.7에서 1라디안,
    // 빨리 치다 보통으로 칠 때 박자가 달라 0.4라디안 튀었다(EOLLA-304 측정). typing이 아니면(쓰다듬는 동안) 화면에 글자가 오르지 않는다.
    private func workPose(_ work: PetWork, t: CGFloat, now: CFTimeInterval, typing: Bool, away: Bool, petted: WorkAngles, by pet: CGFloat) -> (head: SCNVector3, armL: SCNVector3, armR: SCNVector3, lift: CGFloat, tail: CGFloat, bow: CGFloat) {
        if work != workShown || away != workAway {
            workSwitch = (workOut, now, 0.2)
            workShown = work
            workAway = away
        }
        var pose: WorkAngles
        var tail: CGFloat = 0, bow: CGFloat = 0
        switch work {
        case .typing where keyLies, .fast where keyLies:
            // 하프물범: 엎드린 채 고개를 살짝 숙이고, 옆에 펼친 앞지느러미 끝을 번갈아 들었다 바닥을 톡톡 친다.
            let rate: CGFloat = work == .fast ? 20 : 11, lift: CGFloat = work == .fast ? 0.32 : 0.22
            let tapL = max(0, sin(t * rate)) * lift, tapR = max(0, sin(t * rate + .pi)) * lift
            pose = (SCNVector3(0.1 + sin(t * rate / 2) * 0.03, 0, 0), SCNVector3(-tapL, 0, -tapL), SCNVector3(-tapR, 0, tapR), 0)
        case .typing where keyUndulates, .fast where keyUndulates:
            // 물범: 앞지느러미를 가슴 앞으로 내밀어 자판 위에 얹고 번갈아 톡톡 친다(sealReach, sealTwist, sealFold).
            let rate: CGFloat = work == .fast ? 20 : 11, lift: CGFloat = work == .fast ? 0.3 : 0.2
            pose = (SCNVector3(0.12 + sin(t * rate / 2) * 0.03, 0, 0),
                    SCNVector3(Self.sealReach - max(0, sin(t * rate)) * lift, Self.sealTwist, Self.sealFold),
                    SCNVector3(Self.sealReach - max(0, sin(t * rate + .pi)) * lift, -Self.sealTwist, -Self.sealFold),
                    work == .fast ? abs(sin(t * rate)) * 0.15 : 0)
        case .typing where keySwims, .fast where keySwims:
            // 바다거북: 고개를 숙여 화면을 보고, 옆으로 펼친 앞 지느러미를 번갈아 파닥인다. 다리가 짧아 자판에 닿지 않으니 치는 시늉만 한다.
            // 빨리 칠 때는 파닥파닥 빨라진다.
            let rate: CGFloat = work == .fast ? 20 : 10, lift: CGFloat = work == .fast ? 0.32 : 0.28
            pose = (SCNVector3(0.12 + sin(t * rate / 2) * 0.03, 0, 0),
                    SCNVector3(0, Self.flipperFold, -max(0, sin(t * rate)) * lift),
                    SCNVector3(0, -Self.flipperFold, max(0, sin(t * rate + .pi)) * lift),
                    work == .fast ? abs(sin(t * rate)) * 0.15 : 0)
        case .typing where keyHops, .fast where keyHops:
            // 참새: 날개로는 자판을 칠 수 없어 부리로 콕콕 쫀다. 보통으로 칠 때는 세 번 쪼고 고개를 들어 갸웃하며 화면을 보고(1.9초마다),
            // 빨리 칠 때는 쉬지 않고 쪼며 반쯤 편 날개를 퍼덕인다(sitPose의 workWings). 쪼는 동안 몸도 앞으로 숙인다(workLean).
            let deep = 0.5 + 0.5 * headHeight
            bow = 0.16 * headHeight
            func peck(_ x: CGFloat) -> CGFloat { let s = sin(.pi * (x - floor(x))); return s * s * deep }
            if work == .fast {
                pose = (SCNVector3(0.06 + 0.34 * peck(t * 4.6), 0, sin(t * 2.3) * 0.08), SCNVector3Zero, SCNVector3Zero, peck(t * 4.6 + 0.5) * 0.25)
            } else {
                let turns = t / 1.9, x = (turns - floor(turns)) * 1.9, side: CGFloat = floor(turns).truncatingRemainder(dividingBy: 2) == 0 ? 1 : -1
                let look = Self.smoothstep((x - 0.92) / 0.12) * (1 - Self.smoothstep((x - 1.76) / 0.12))
                pose = (SCNVector3(x < 0.9 ? 0.04 + 0.36 * peck(x / 0.3) : 0.04 - 0.1 * look, 0, side * 0.2 * look), SCNVector3Zero, SCNVector3Zero, 0)
            }
        case .typing where keyToddles, .fast where keyToddles:
            // 올빼미: 부리로 한 자씩 꾹 눌러 치고, 두 번 칠 때마다 고개를 들어 이쪽저쪽으로 크게 갸웃하며 화면을 한참 본다(2.8초마다).
            // 빨리 칠 때는 반쯤 편 날개를 퍼덕이며 쉬지 않고 쪼지만, 참새보다 느리고 고개를 크게 움직인다.
            let deep = 0.6 + 0.4 * headHeight
            bow = 0.16 * headHeight
            func peck(_ x: CGFloat) -> CGFloat { let s = sin(.pi * (x - floor(x))); return s * s * deep }
            if work == .fast {
                pose = (SCNVector3(0.04 + 0.3 * peck(t * 3.2), 0, sin(t * 1.6) * 0.12), SCNVector3Zero, SCNVector3Zero, peck(t * 3.2 + 0.5) * 0.3)
            } else {
                let turns = t / 2.8, x = (turns - floor(turns)) * 2.8, side: CGFloat = floor(turns).truncatingRemainder(dividingBy: 2) == 0 ? 1 : -1
                let look = Self.smoothstep((x - 1.15) / 0.3) * (1 - Self.smoothstep((x - 2.4) / 0.3))
                pose = (SCNVector3(x < 1.1 ? 0.04 + 0.32 * peck(x / 0.55) : 0.04 - 0.08 * look, 0, side * 0.36 * look), SCNVector3Zero, SCNVector3Zero, 0)
            }
        case _ where keyStruts:
            // 독수리: 맥북에 올라서서 발로 자판을 밟는다(PetTread). 몸을 조금 숙이고, 빨리 칠 때는 더 숙인다. 고개는 몸이 기운 만큼 되돌려 붙박아 둔다(stepTread).
            // 부리로 쫄 때는 고개만 까딱거려 어색했다(사용자 의견, 2026-12-26).
            bow = work == .fast ? 0.12 : work == .typing ? 0.05 : 0
            pose = (treadGaze, SCNVector3Zero, SCNVector3Zero, 0)
        case .typing, .fast:
            // 손을 앞으로 내민 자세에서 번갈아 들었다 놓는다.
            let rate: CGFloat = work == .fast ? 22 : 12
            let reach: CGFloat = work == .fast ? 0.38 : 0.3
            pose = (SCNVector3(0.06 + sin(t * rate / 2) * 0.025, 0, 0),
                    SCNVector3(-(0.7 + max(0, sin(t * rate)) * reach), 0, 0),
                    SCNVector3(-(0.7 + max(0, sin(t * rate + .pi)) * reach), 0, 0),
                    work == .fast ? abs(sin(t * rate)) * 0.18 : 0)
            tail = sin(t * (work == .fast ? 6 : 2)) * 0.08
        case .thinking where keyHops || keyToddles:
            // 참새: 고개를 이쪽저쪽으로 톡톡 갸웃하며 화면을 본다. 올빼미는 더 크게, 천천히 눕힌다.
            pose = (SCNVector3(-0.04, 0, keyToddles ? 0.46 * max(-1, min(1, sin(t * 0.9) * 2.6)) : 0.26 * max(-1, min(1, sin(t * 1.2) * 7))), SCNVector3Zero, SCNVector3Zero, 0)
        case .thinking:
            // 화면을 보며 고개를 갸웃하고 앞발을 내린다. 바다거북은 지느러미를 모은 채 둔다.
            let fold: CGFloat = keySwims && !keyUndulates ? Self.flipperFold : 0
            let sitSeal = keyUndulates && !keyLies, sealArm: CGFloat = sitSeal ? Self.sealFold : 0, sealDown: CGFloat = sitSeal ? -0.45 : 0
            pose = (SCNVector3(-0.04, 0, 0.2 + sin(t * 0.8) * 0.03), SCNVector3(sealDown, fold, -0.05 + sealArm), SCNVector3(sealDown, -fold, 0.05 - sealArm), 0)
        }
        if typing, work != .thinking, !keyStruts, now >= nextScribble {
            nextScribble = now + (work == .fast ? 0.1 : 0.28)
            laptop?.scribble()
        }
        if away { (pose, tail) = (Self.mirrored(pose), -tail) }
        if keyStruts {
            pose.head.x -= tread.pitch
            pose.head.z -= tread.roll
        }
        if pet > 0 { pose = Self.mix(pose, petted, pet) }
        if let fade = workSwitch {
            let w = Self.smoothstep(CGFloat(now - fade.at) / fade.length)
            if w < 1 {
                pose = Self.mix(fade.from, pose, w)
            } else {
                workSwitch = nil
            }
        }
        workOut = pose
        return (pose.head, pose.armL, pose.armR, pose.lift, tail, bow)
    }

    // 움직임 줄이기에서 독수리는 자판 위에 가만히 올라서 있다.
    private func standOnLaptop() {
        tread.settle()
        body.position.y = tread.height
        laptop?.node.position.z = tread.place
    }

    // 비동기 문맥에서 SCNNode.runAction의 async 버전이 골라지지 않게 감싼다(끝날 때까지 기다리지 않는다).
    private func play(_ node: SCNNode?, _ action: SCNAction, key: String? = nil) {
        if let key { node?.runAction(action, forKey: key) } else { node?.runAction(action) }
    }

    // 새가 발을 바닥에 붙인 채 몸을 숙이거나 편다(먹이 연출). 몸을 돌리고 옮기는 동작과 다리를 되돌리는 동작을 같은 시간에 건다.
    // 걷다 멈춘 몸을 내려놓던 동작(restPose)이 남아 있으면 지우고 지금 자세에서 이어 간다.
    private func bow(to angle: CGFloat, over seconds: Double) {
        let hip = hipShift(angle)
        for (node, goal, y, z) in [(body, angle, hip.y, hip.z)] + ["legBL", "legBR"].compactMap({ parts[$0] }).map({ ($0, -angle, $0.position.y, $0.position.z) }) {
            node.removeAction(forKey: "rest")
            let start = node.position, from = node.eulerAngles.x
            node.runAction(.customAction(duration: seconds) { node, elapsed in
                let p = min(1, elapsed / CGFloat(seconds)), e = p * p * (3 - 2 * p)
                node.eulerAngles.x = from + (goal - from) * e
                node.position.y = start.y + (y - start.y) * e
                node.position.z = start.z + (z - start.z) * e
            }, forKey: "bow")
        }
    }

    // 독수리가 뜯어 먹는 자세. 몸을 숙이는 각도(lean)와 음식을 두는 거리(near, 음식 크기의 몇 배인지)다.
    // 단계마다 키와 목 길이가 달라, 부리 끝이 음식에 닿고 바닥에 묻히지 않게 측정해 정했다. 목이 짧은 아기와 꼬마는 숙이면 부리가 몸 쪽으로 말려 들어와 음식을 발치까지 당겨 둔다.
    private var tearing: (lean: CGFloat, near: CGFloat) {
        switch Self.model(key)?.stage { case "baby": (0.5, -2); case "little": (1.12, -0.4); default: (1.2, 0.5) }
    }

    // MARK: 통째로 삼키기(올빼미)
    // 몸을 숙여 먹이를 물고(0.36초), 문 채로 일어나 앞을 본 뒤(0.7초), 고개를 젖히며 두 번에 나눠 삼킨다(1.25초). 먹이는 부리를 따라다니며 줄어든다.
    // 먹이와 부리가 한 프레임도 어긋나지 않게 동작으로 걸지 않고 프레임 구동(tick)이 몸, 고개, 다리, 먹이를 한꺼번에 놓는다. 시작할 때의 자세에서 이어 간다.
    private static let gulpLength: Double = 1.56
    private var gulp: (start: CFTimeInterval, food: SCNNode, spot: SCNVector3, size: CGFloat, tall: CGFloat, from: [String: (angles: SCNVector3, place: SCNVector3)])?

    private func startGulp(_ food: SCNNode, size: CGFloat) {
        var from: [String: (angles: SCNVector3, place: SCNVector3)] = [:]
        for (name, node) in [("body", body as SCNNode?), ("head", parts["head"]), ("legBL", parts["legBL"]), ("legBR", parts["legBR"])] {
            guard let node else { continue }
            node.removeAllActions()
            from[name] = (node.eulerAngles, node.position)
        }
        food.removeAllActions()
        gulp = (CACurrentMediaTime(), food, food.position, size, food.childNodes.first.map { CGFloat($0.boundingBox.max.y) } ?? 2, from)
        boost(Self.gulpLength)
    }

    // 몸을 부풀리는 정도(stepRest의 puff)를 돌려준다. 삼킬 때마다 몸이 살짝 불룩해진다.
    private func stepGulp(_ now: CFTimeInterval) -> CGFloat {
        guard let gulp, let head = parts["head"], let box = head.geometry?.boundingBox else { return 1 }
        let x = CGFloat(now - gulp.start), s = Self.smoothstep, tall = headHeight
        let down = s(x / 0.27) - s((x - 0.36) / 0.3)
        let toss = s((x - 0.76) / 0.16) - s((x - 1.28) / 0.24)
        let swallows = Self.pulse(x - 0.9, 0.18) + Self.pulse(x - 1.1, 0.18)
        let lean = (0.24 + 0.1 * tall) * down - 0.06 * toss, hip = hipShift(lean), w = s(x / 0.2)
        func bend(_ node: SCNNode?, _ name: String, _ angle: CGFloat) {
            guard let node, let from = gulp.from[name] else { return }
            node.eulerAngles = Self.mix(from.angles, SCNVector3(angle, 0, 0), w)
        }
        bend(body, "body", lean)
        body.position = Self.mix(gulp.from["body"]?.place ?? SCNVector3Zero, SCNVector3(0, hip.y, hip.z), w)
        for name in ["legBL", "legBR"] { bend(parts[name], name, -lean) }
        // 고개를 젖힐 때는 뒤로 조금 물리며 내려, 턱이 들린 만큼 목이 비어 보이지 않게 한다.
        bend(head, "head", (0.38 + 0.1 * tall) * down - 0.36 * toss - 0.1 * swallows)
        places.head = SCNVector3(0, -(0.4 + 0.4 * tall) * toss, -0.8 * toss)
        layPlaces(places)
        // 먹이: 가장 숙였을 때 부리로 폴짝 올라오고, 그 뒤로는 부리를 따라다닌다. 삼킬 때마다 부리 속으로 들어가며 줄어든다.
        let left = 1 - 0.45 * s((x - 0.92) / 0.12) - 0.55 * s((x - 1.12) / 0.12), size = gulp.size * max(0.01, left)
        let beak = SCNVector3(0, box.min.y + (box.max.y - box.min.y) * 0.33, box.max.z + 0.5 * gulp.size * left - 0.6 * (1 - left))
        var hold = head.convertPosition(beak, to: gulp.food.parent)
        hold.y -= gulp.tall * size * 0.5
        let caught = s((x - 0.26) / 0.1)
        gulp.food.position = Self.mix(gulp.spot, hold, caught)
        gulp.food.scale = SCNVector3(size, size, size)
        gulp.food.isHidden = left < 0.02
        return 1 + 0.05 * (Self.pulse(x - 1.0, 0.24) + Self.pulse(x - 1.2, 0.28))
    }

    // 기다린 뒤에도 같은 먹이가 진행 중인지. 취소되거나 끌어서 끝났으면 멈춘다.
    private func mealContinues(after seconds: Double, id: Int) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled && mealID == id
    }

    // 음식을 장면에 넣고 떨어뜨린다. 바닥에 닿으면 한 번 튄다. 창을 먼저 옮겼으면(mealLead) 다 옮긴 자리로 맞추고,
    // 창이 옮겨진 만큼 음식을 반대로 옮겨 바탕화면의 제자리에 떨어뜨린다(stepMealWalk).
    private func dropFood(_ node: SCNNode, reduced: Bool) {
        scene.rootNode.addChildNode(node)
        if mealLead != nil { stepMealWalk(.infinity, interaction: (view as? PetSCNView)?.interaction) }
        guard !reduced else { return }
        node.position.y += 7
        let fall = SCNAction.moveBy(x: 0, y: -7, z: 0, duration: 0.28)
        fall.timingMode = .easeIn
        let hop = SCNAction.moveBy(x: 0, y: 0.8, z: 0, duration: 0.1)
        hop.timingMode = .easeOut
        node.runAction(.sequence([fall, hop, hop.reversed()]))
    }

    // 음식을 떨어뜨리기 전에 바탕화면 창을 먹이 쪽으로 먼저 옮기고(mealLead, EOLLA-307), 먹이까지 걷는 동안 창을 따라 옮긴다(mealWalk, EOLLA-288).
    // 창이 다 따라가지 못한 만큼(화면 끝)만 장면 안에서 펫을 옮긴다. now가 무한이면 다 옮긴 자리로 맞춘다. 걷기가 끝나면 둘 다 끝낸다.
    // 창이 따라가지 않는 장면(확인용 렌더링)에서는 펫을 장면 안에서 옮긴다.
    private func stepMealWalk(_ now: CFTimeInterval, interaction: DesktopPetController?) {
        // 프레임 구동이 먼저 걷기를 끝냈으면 걷기 끝의 부름(now가 무한)은 할 일이 없다. 그대로 두면 창을 출발 자리로 되돌린다.
        guard mealWalk != nil || mealLead != nil else { return }
        // 먼저 옮기는 창은 천천히 출발해 천천히 멈춘다. 한 프레임에 옮기는 거리가 작아야 펫이 제자리에서 흔들리지 않는다.
        var lead: CGFloat = 0
        if let plan = mealLead {
            let p = plan.duration > 0 ? min(1, max(0, CGFloat(now - plan.start) / CGFloat(plan.duration))) : 1
            lead = plan.distance * p * p * (3 - 2 * p)
        }
        // 처음 모습대로 일정한 빠르기(초당 5.5칸)로 걷는다(EOLLA-306).
        var want: CGFloat = 0
        var progress: CGFloat = 0
        if let walk = mealWalk {
            progress = walk.duration > 0 ? min(1, max(0, CGFloat(now - walk.start) / CGFloat(walk.duration))) : 1
            want = walk.distance * progress
        }
        // 창은 먼저 옮긴 만큼과 걸은 만큼 가운데 먼 쪽까지 간다. 먼저 옮긴 만큼은 펫이 창 안에서 걷는다.
        let target = abs(want) > abs(lead) ? want : lead
        if let interaction, let view, view.bounds.height > 0, let scale = camera.camera?.orthographicScale {
            let perPoint = 2 * scale / view.bounds.height
            let moved = interaction.mealWalk(to: target / perPoint) * perPoint
            walkNudge = interaction.walkNudge * perPoint
            turn.position.x = want - moved
            // 창은 정수 pt로 옮겨지고 남은 소수(walkNudge)는 펫만 옮겨 그린다. 음식은 창이 실제로 옮겨진 만큼만 되돌린다.
            if let foodX = mealWalk?.foodX ?? mealLead?.foodX { food?.position.x = foodX - (moved - walkNudge) }
        } else {
            turn.position.x = want
        }
        if progress >= 1 {
            mealWalk = nil
            mealLead = nil
        }
    }

    // 먹이 연출을 끝내거나 취소한다. 걸어간 만큼을 바탕화면 창에 넘기고 앉은 모습으로 돌아간다.
    // 창을 먼저 옮긴 뒤 걷기 전에 끝나면(끌기 등) 펫이 장면 안에서 옮겨진 만큼 창을 되돌려 펫은 바탕화면 제자리에 남는다.
    private func endMeal(sitting: Bool = false) {
        mealTask?.cancel()
        mealTask = nil
        mealWalk = nil
        mealLead = nil
        food?.removeFromParentNode()
        food = nil
        mealWalking = false
        mealFacing = nil
        mealGlance = nil
        mealCrouch = false
        mealShut = false
        mealAct = nil
        gulp = nil
        morsel?.node.removeFromParentNode()
        morsel = nil
        guard let id = mealID else { return }
        noteHead()
        mealID = nil
        if sitting && driving && !scene.isPaused { boost(0.9) } else { refreshFrameRate() }
        // 창 높이에 대한 비율로 넘긴다. 카메라 크기는 단계와 품종마다 달라서(어른 19.5 등) 장면 단위 그대로 넘기면 창이 덜 옮겨져 툭 튀었다.
        let shift = CGFloat(turn.position.x) / (2 * (camera.camera?.orthographicScale ?? 18))
        turn.removeAllActions()
        turn.position.x = 0
        // 새는 앉은 몸과 선 몸이 같아 앞으로 기운 각도를 바로 바꾸면 몸 전체가 한 프레임에 끄덕였다. 프레임 구동(tick)이 천천히 옮긴다.
        if !(keyFlies && driving) { turn.eulerAngles.x = 0.22 }
        // 갈매기는 돌던 각도를 한 프레임 놓치면 머리가 툭 밀렸다(먹으러 가다 붙잡혔을 때). 지금 각도에서 프레임 구동이 마저 돌린다.
        if gull != nil, driving { yaw = turn.eulerAngles.y }
        // 다 먹고 앉을 때는 처음 모습대로 앉은 모델로 바로 바꾸고, 프레임 구동이 화면 쪽으로 돌린다(EOLLA-306).
        // 바꾸는 순간 몸이 0에서 시작해 살짝 눌렸다 펴진다(poseAt, EOLLA-287). 선 채로 머물다 천천히 앉게 했을 때(EOLLA-305)와
        // 0.2초에 털썩 앉게 했을 때(EOLLA-304)는 먹고 난 만족한 느낌이 처음과 달랐다(사용자 의견, 2026-12-10).
        // 앉은 모델은 걷던 각도(옆으로 1.15)가 아니라 앉아서 볼 각도로 바로 놓는다. 전에는 걷던 각도에서 앉은 각도까지
        // 앉은 채 엉덩이를 축으로 빙 돌아 어색했다(사용자 의견, 2026-12-12, EOLLA-308). 모델이 바뀌는 순간이라 각도가 바뀌는 것은 보이지 않는다.
        // 앉아서 볼 각도는 프레임 구동의 목표와 같다(스스로 고르는 시선이면 보던 쪽의 75%, sitPose와 attention).
        // 그 각도가 지금 바라보는 쪽의 반대면(먹이를 화면 가운데의 반대쪽에 둘 수밖에 없었을 때) 거울상을 바로 바꾸지 않고 먹던 쪽의 같은 각도에 놓는다.
        // 다 먹자마자 반대쪽이나 정면으로 시선을 옮기며 돌아앉지 않게, 한동안 보던 쪽을 본다. 걷지 않는 화면(관리 창, 메뉴 막대)도 같다.
        if sitting {
            look = .rest
            lookUntil = CACurrentMediaTime() + .random(in: 4...9)
        }
        if sitting && keyIsWalk {
            show(Self.baseID(key))
            let rest = restYaw(key) * (liveMood.roams && !still ? 0.75 : 1)
            let want = rest * seenSide >= 0 || abs(rest) <= 0.10 ? rest : -rest
            // 반대면 바라보는 쪽도 먹던 쪽으로 잠시 붙잡는다. 붙잡지 않으면 프레임 구동이 곧바로 화면 가운데 쪽으로 돌아앉혔다.
            if want != rest {
                facing = -facing
                facingHeldUntil = lookUntil
            }
            // 머리 자리는 show가 걷던 머리에 맞춰 두었다(swapOffset). 각도를 바꾼 만큼 머리가 옮겨지므로 그만큼 더 맞춘다.
            let center = { () -> SCNVector3? in
                guard let head = self.parts["head"] else { return nil }
                let (lo, hi) = head.boundingBox
                guard lo.x <= hi.x else { return nil }
                return head.convertPosition(SCNVector3((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (lo.z + hi.z) / 2), to: self.sway.parent ?? self.scene.rootNode)
            }
            let before = center(), walked = yaw
            // 새는 앉은 몸과 선 몸이 거의 같아 각도를 바로 바꾸면 한 프레임에 휙 돌아 보였다. 참새는 먹던 쪽에서 콩 뛰어 돌아앉고(tick의 yaw), 다른 새는 발을 번갈아 떼며 천천히 돌아선다(waddle, PetGull, sitPose의 steps).
            if keyFlies {
                if keyHops {
                    hopAt = CACurrentMediaTime()
                    hopBig = false
                } else if keyToddles {
                    shuffleAt = CACurrentMediaTime()
                }
                poseAt = -10
            } else {
                yaw = want
                turn.eulerAngles.y = yaw
            }
            if !keyFlies, let before, let after = center() {
                let dx = before.x - after.x, dy = before.y - after.y
                if hypot(dx + swapOffset.x, dy + swapOffset.y) < 14 {
                    swapOffset.x += dx
                    swapOffset.y += dy
                    sway.position = SCNVector3(swapOffset.x + walkNudge, raise + lift + swapOffset.y, 0)
                } else {
                    // 머리를 다 이을 수 없을 만큼 멀면(show의 한도와 같다) 머리가 튀지 않게 걷던 각도에 두고 전처럼 천천히 돌린다.
                    yaw = walked
                    turn.eulerAngles.y = yaw
                }
            }
        }
        resetPose()
        previousMood = nil
        onMealEnd?(id, shift)
    }

    // 금은 시간이 지날수록 늘고, 흔들림은 점점 잦고 커진다. 30분부터는 짧게 움찔움찔하며 기다린다.
    private func animateEgg(_ phase: EggPhase, mood: PetMood, reduced: Bool) {
        let order: [EggPhase] = [.calm, .cracked, .cracking, .ready, .hatching]
        let step = order.firstIndex(of: phase) ?? 0
        parts["crack"]?.isHidden = step < 1
        parts["crack2"]?.isHidden = step < 2
        parts["peek"]?.isHidden = phase != .hatching
        if phase == .hatching { hatch(reduced: reduced); return }
        // 누르기 전에 인사하면 기존처럼 폴짝 뛴다. 그동안 흔들림은 쉰다.
        guard !reduced, mood != .happy, mood != .held else { return }
        switch phase {
        case .ready:
            let twitch = SCNAction.sequence([
                .rotateTo(x: 0, y: 0, z: 0.07, duration: 0.05), .rotateTo(x: 0, y: 0, z: -0.07, duration: 0.07),
                .rotateTo(x: 0, y: 0, z: 0.05, duration: 0.06), .rotateTo(x: 0, y: 0, z: 0, duration: 0.06)
            ])
            let squash = SCNAction.sequence([.scale(to: 0.96, duration: 0.08), .scale(to: 1, duration: 0.14)])
            body.runAction(.repeatForever(.sequence([.wait(duration: 0.9, withRange: 0.6), .group([twitch, squash]), .wait(duration: 0.15), twitch])))
            // 알 둘레에서 작은 빛이 번갈아 깜빡이며 곧 무언가 나온다고 알린다.
            effects.twinkle(around: anchor(0.55), radius: halfWidth + 1.6, size: 1.05)
        default:
            let wait: TimeInterval = phase == .calm ? 5 : phase == .cracked ? 3.2 : 1.8
            let angle: CGFloat = phase == .calm ? 0.06 : phase == .cracked ? 0.08 : 0.1
            wobbleEgg(wait: wait, angle: angle)
        }
    }

    // 알 흔들림. 매번 기울기와 처음 기우는 쪽을 조금씩 바꾸고 부드럽게 오간다. 같은 각도로 똑같이 흔들리면 기계처럼 보였다.
    private func wobbleEgg(wait: TimeInterval, angle: CGFloat) {
        let tilt = angle * .random(in: 0.7...1.2) * (Bool.random() ? 1 : -1)
        func lean(_ z: CGFloat, _ duration: TimeInterval) -> SCNAction {
            let move = SCNAction.rotateTo(x: 0, y: 0, z: z, duration: duration)
            move.timingMode = .easeInEaseOut
            return move
        }
        let next = SCNAction.run { [weak self] _ in DispatchQueue.main.async { if self?.key == "egg" { self?.wobbleEgg(wait: wait, angle: angle) } } }
        body.runAction(.sequence([.wait(duration: wait, withRange: wait * 0.4), lean(tilt, 0.22), lean(-tilt * 0.8, 0.32), lean(0, 0.24), next]), forKey: "wobble")
    }

    // 웅크렸다가 빛나며 뚜껑이 튀어 오르고 어두운 속이 드러난다. 1.5초 안에 끝난다.
    private func hatch(reduced: Bool) {
        if !reduced { boost(2.5) }
        flash(peak: 0.5, duration: reduced ? 0.4 : 1.2)
        let open = SCNVector3(1, 10, -0.5)
        guard let cap = parts["cap"] else { return }
        // 금은 뚜껑과 몸통이 맞닿은 자리에 그려 둔 선이라, 뚜껑이 열린 뒤에도 두면 허공에 뜬다. 뚜껑이 뜨는 순간 지운다.
        let cracks = ["crack", "crack2"].compactMap { parts[$0] }
        if reduced {
            cap.position = open
            cap.eulerAngles = SCNVector3(-0.25, 0, -0.45)
            for crack in cracks { crack.isHidden = true }
            return
        }
        // 웅크림(납작), 튀어 오름(길쭉), 제자리 순서다.
        squash(body, [(1, 1, 1), (1.06, 0.9, 1.06), (0.97, 1.06, 0.97), (1, 1, 1)], times: [0, 0.36, 0.6, 1], duration: 0.5)
        let pop = SCNAction.group([.move(to: open, duration: 0.28), .rotateTo(x: -0.25, y: 0, z: -0.45, duration: 0.28)])
        pop.timingMode = .easeOut
        cap.runAction(.sequence([.wait(duration: 0.18), pop]))
        for crack in cracks { crack.runAction(.sequence([.wait(duration: 0.18), .hide()])) }
        // 뚜껑이 열리는 순간 반짝이가 크게 퍼지고, 조금 뒤 작은 반짝이가 한 번 더 퍼진다.
        let mouth = anchor(0.72)
        effects.burst(at: mouth, count: 16, distance: 8...14, size: 1.25, delay: 0.2)
        effects.burst(at: mouth, count: 9, distance: 5...9, size: 0.85, delay: 0.55)
    }

    private func squash(_ node: SCNNode, _ scales: [(CGFloat, CGFloat, CGFloat)], times: [NSNumber], duration: TimeInterval) {
        let animation = CAKeyframeAnimation(keyPath: "scale")
        animation.values = scales.map { NSValue(scnVector3: SCNVector3($0.0, $0.1, $0.2)) }
        animation.keyTimes = times
        animation.duration = duration
        animation.timingFunctions = Array(repeating: CAMediaTimingFunction(name: .easeInEaseOut), count: max(1, scales.count - 1))
        node.addAnimation(SCNAnimation(caAnimation: animation), forKey: "squash")
    }

    // 알에서 막 나온 아기가 작게 튀어나왔다가 제 크기로 자리 잡는다. 빛은 남았다가 사라진다.
    private func arrive(reduced: Bool) {
        flash(peak: 0.4, duration: reduced ? 0.3 : 0.6, rising: false)
        guard !reduced else { return }
        // 몸 크기만 쓰는 동작을 지운다. 모두 지우면 방금 건 쉬는 동작(하품 등)과 추위 떨림의 순서까지 지워졌다.
        body.removeAction(forKey: "arrive")
        body.removeAction(forKey: "popIn")
        body.scale = SCNVector3(0.6, 0.6, 0.6)
        let grow = SCNAction.scale(to: 1.08, duration: 0.22)
        grow.timingMode = .easeOut
        body.runAction(.sequence([grow, .scale(to: 1, duration: 0.16)]), forKey: "arrive")
        burstAround()
    }

    // 펫을 바꿀 때 새 펫이 나오는 모습. 앞 펫이 줄어 사라지는 동안(0.16초)은 숨겨 두었다가 톡 튀어나온다.
    // 바로 키우면 줄어드는 앞 펫과 한 프레임 겹쳐 두 펫이 섞인 모습이 보였다(2026-11-17).
    private func popIn() {
        flash(peak: 0.3, duration: 0.5, rising: false)
        body.removeAction(forKey: "arrive")
        body.removeAction(forKey: "popIn")
        body.scale = SCNVector3(0.01, 0.01, 0.01)
        let grow = SCNAction.scale(to: 1.08, duration: 0.2)
        grow.timingMode = .easeOut
        body.runAction(.sequence([.wait(duration: 0.15), grow, .scale(to: 1, duration: 0.12)]), forKey: "popIn")
        burstAround()
    }

    // 따뜻한 빛을 잠깐 더해 몸 전체를 환하게 한다. 빛은 색에 곱해지므로 밝은 껍질은 환해지고 눈과 알 속은 어둡게 남는다.
    private func flash(peak: CGFloat, duration: TimeInterval, rising: Bool = true) {
        let animation = CAKeyframeAnimation(keyPath: "intensity")
        let top = peak * 1600
        animation.values = rising ? [0, top, top, 0] : [top, 0]
        animation.keyTimes = rising ? [0, 0.3, 0.55, 1] : [0, 1]
        animation.duration = duration
        glow.light?.addAnimation(SCNAnimation(caAnimation: animation), forKey: "glow")
    }
}

struct PetSceneView: NSViewRepresentable {
    var modelID = "egg"
    var color = PetPalette.defaultID
    var mood: PetMood = .idle
    var reducedMotion = false
    var rare = false
    var interaction: DesktopPetController? = nil
    var closeUp = false
    var egg: EggPhase? = nil
    var celebration = 0
    var showBounds = false
    var walking = 0
    // 지금 보여 주는 펫 기록과 모습(PetRecord.sceneKey). 바뀌면 바꾸는 연출을 한다(switchPet). nil이면 연출하지 않는다.
    // 같은 펫의 모습만 바꿔도 연출한다(EOLLA-204).
    var petKey: String? = nil
    var meal: PetMeal? = nil
    // 바탕화면이 아닌 곳에서 먹이 연출이 끝났을 때. 바탕화면은 DesktopPetController가 받는다.
    var onMealEnd: ((Int) -> Void)? = nil
    var silhouette = false
    // 같이 일하는 모습(맥북 보기). nil이면 맥북이 없다.
    var work: PetWork? = nil
    // 쓰다듬는 중
    var petting = false
    // 화면에 펫을 맞춘다(메뉴 막대 무대). 화면의 가로 대 세로 비율과, 펫이 차지할 높이 비율이다.
    var fit: (aspect: CGFloat, fill: CGFloat)? = nil
    // 가려져 보이지 않는 동안 그리기를 멈춘다.
    var paused = false
    var weather: PetWeather?
    // 배고프거나 목마를 때 떠올리는 음식(PetStore.craving). 바탕화면 펫만 생각 풍선으로 보여 준다.
    var craving: [String] = []
    // 첫 만남의 알: 포인터 쪽 기울기와 콩닥 횟수(바뀔 때마다 한 번 콩닥).
    var lean: CGPoint = .zero
    var heartbeats = 0
    // 연달아 누를 때의 작은 반응. 바뀔 때마다 greetLevel만큼 반응한다(PetStore.greetLevel).
    var greets = 0
    var greetLevel = 0
    var power: PetPower = .plugged
    // 관리 화면과 도감은 앉은 모습만 사용하므로 다른 자세를 미리 만들지 않는다.
    var displayOnly = false
    // displayOnly 장면 가운데 크게 보이는 것만 4배 안티앨리어싱으로 그린다.
    var crisp = false
    // 다음 단계 모델 이름. 바탕화면 장면이 미리 풀어 자라는 순간 멈칫하지 않게 한다.
    var upcoming: String? = nil
    // 바탕화면이 아닌 곳(튜토리얼 카드)의 우클릭과 Control 클릭. 바탕화면 펫은 interaction이 메뉴를 띄운다.
    var onRightClick: ((NSEvent, NSView) -> Void)? = nil
    // 바탕화면이 아닌 곳에서 짧게 눌렀을 때. 주면 누르기를 이 뷰가 직접 받는다(SwiftUI 탭 대신, 끌기와 나누려고).
    var onTap: (() -> Void)? = nil
    // 좌우로 끌어 펫을 돌려 본다(관리 창 무대, EOLLA-281).
    var spins = false
    // 생각 풍선을 곧바로 띄우고 쉬지 않고 번갈아 보여 준다(튜토리얼의 배고픔 단계).
    var briskThoughts = false
    // 입은 치장 아이템과 크기(PetOutfits, EOLLA-292). 자리마다 하나씩 여럿이다. 입을 수 없는 아이템은 부르는 쪽이 빼고 준다(PetStore.sceneOutfits).
    var outfits: [PetWornOutfit] = []
    // 무대 맞춤에서 머리 위에 늘 비워 둘 높이(펫 키에 대한 비율, 아이템 화면). nil이면 입은 아이템만큼만 넣는다.
    var outfitRoom: CGFloat? = nil
    // 아이템 화면: 스스로 움직이지 않고 돌린 각도를 그대로 둔다. spinResets가 바뀌면 되돌리고, 돌린 각도가 남았는지 onRotated로 알린다.
    var still = false
    var spinResets = 0
    var onRotated: ((Bool) -> Void)? = nil
    // 걷거나 달리는(새는 나는) 방향(PetSceneController.heading). 1 오른쪽, 0 화면 쪽, -1 왼쪽. nil이면 옆으로 걷는다.
    var heading: CGFloat? = nil
    #if DEBUG
    // 펫 작업실에서 고른 짓. 번호가 바뀔 때마다 한 번 한다.
    var act: (name: String, number: Int)? = nil
    #endif

    func makeCoordinator() -> PetSceneController { PetSceneController() }
    func makeNSView(context: Context) -> SCNView {
        let view = PetSCNView()
        view.interaction = interaction
        interaction?.attach(view)
        view.backgroundColor = .clear
        view.scene = context.coordinator.scene
        context.coordinator.view = view
        view.pointOfView = context.coordinator.camera
        // 도감과 상점의 작은 칸은 2배로 그려 GPU를 아낀다. 바탕화면 펫도 멈춘 그림으로는 2배와 차이가 보이지 않아(2026-11-17) 2배였는데,
        // 숨쉬기처럼 1px보다 작게 움직이면 블록의 곧은 윤곽선이 0.5px씩 한꺼번에 넘어가 숨이 뚝뚝 끊겨 보였다(사용자 제보).
        // 4배면 0.25px씩 두 배 잘게 넘어간다. 바탕화면 창 크기(440x360px)에서 그리는 시간은 2배와 같았다(0.4ms, EOLLA-304 측정).
        view.antialiasingMode = displayOnly && !crisp ? .multisampling2X : .multisampling4X
        view.preferredFramesPerSecond = 30
        view.autoenablesDefaultLighting = false
        // 굳은 화면을 새로 만들 때는 이미 한 인사와 콩닥을 다시 하지 않는다(DesktopPetController.renew).
        if interaction?.renewing == true { (context.coordinator.heartbeats, context.coordinator.greets) = (heartbeats, greets) }
        context.coordinator.displayOnly = displayOnly
        context.coordinator.silhouette = silhouette
        // 도감과 상점의 작은 칸은 여럿이 한꺼번에 움직이므로 초당 30장으로 그린다. 프레임마다 메인 스레드에서 자세를 계산하기 때문이다.
        context.coordinator.frameRateLimit = interaction == nil ? (displayOnly && !crisp ? 30 : 60) : nil
        if let interaction {
            context.coordinator.roams = true
            context.coordinator.onMealEnd = { [weak interaction] id, shift in interaction?.mealEnded(id, shift: shift) }
        } else if let onMealEnd {
            context.coordinator.onMealEnd = { id, _ in onMealEnd(id) }
        }
        return view
    }
    static func dismantleNSView(_ view: SCNView, coordinator: PetSceneController) {
        coordinator.stopRendering()
        view.isPlaying = false
        view.scene = nil
    }

    func updateNSView(_ view: SCNView, context: Context) {
        context.coordinator.switchPet(petKey, reduced: reducedMotion)
        context.coordinator.upcoming = upcoming
        context.coordinator.briskThoughts = briskThoughts
        context.coordinator.outfitRoom = outfitRoom
        context.coordinator.still = still
        context.coordinator.onRotated = onRotated
        context.coordinator.heading = heading
        if context.coordinator.spinResets != spinResets {
            context.coordinator.spinResets = spinResets
            context.coordinator.resetSpin()
        }
        context.coordinator.dress(outfits, on: "\(petKey ?? "")|\(modelID)", reduced: reducedMotion)
        context.coordinator.update(modelID: modelID, color: color, mood: mood, reduced: reducedMotion, rare: rare, egg: egg, walking: walking, meal: meal, work: work, petting: petting, craving: craving)
        context.coordinator.updateWeather(weather, reduced: reducedMotion)
        context.coordinator.celebrate(celebration, reduced: reducedMotion)
        context.coordinator.lean = reducedMotion ? .zero : lean
        if context.coordinator.heartbeats != heartbeats {
            context.coordinator.heartbeats = heartbeats
            if !reducedMotion { context.coordinator.heartbeat() }
        }
        if context.coordinator.greets != greets {
            context.coordinator.greets = greets
            if !reducedMotion { context.coordinator.greeted(level: greetLevel) }
        }
        #if DEBUG
        if let act, context.coordinator.acts != act.number {
            context.coordinator.acts = act.number
            context.coordinator.rehearse(act.name)
        }
        #endif
        // 디버그: 부위별 경계 상자. 클릭 판정이 이 상자가 아니라 실제 블록 표면 기준인지 눈으로 비교한다.
        let debug: SCNDebugOptions = showBounds ? [.showBoundingBoxes] : []
        if view.debugOptions != debug { view.debugOptions = debug }
        if let fit { context.coordinator.fit(aspect: fit.aspect, fill: fit.fill * PetSceneController.stageShare(modelID)) } else { context.coordinator.frame(scale: modelID == "egg" && closeUp ? 11 : PetSceneController.viewScale(modelID), height: modelID == "egg" ? nil : PetSceneController.viewHeight(modelID)) }
        // 창이 가려지거나 다른 공간에 있으면 그리기를 멈춘다(PetSCNView.refreshPlaying).
        context.coordinator.power = power
        if let view = view as? PetSCNView {
            view.controller = context.coordinator
            view.onRightClick = onRightClick
            view.onTap = onTap
            view.spins = spins
            view.wantsPlaying = !reducedMotion
            view.wantsPause = paused
            view.refreshPlaying()
        }
        interaction?.refreshMouseRouting()
    }
}

#Preview { PetSceneView(modelID: "baby").frame(width: 320, height: 280) }

// 바탕화면 펫의 전원 상태. 배터리면 조금, 저전력 모드나 발열이면 더 덜 그린다.
enum PetPower { case plugged, battery, saver }

// 바탕화면 펫은 네이티브 입력을 처리한다(interaction). 관리 창 무대는 누르기와 끌어서 돌리기만 이 뷰가 받고(onTap, spins), 다른 화면은 SwiftUI 입력을 쓴다.
final class PetSCNView: SCNView {
    weak var interaction: DesktopPetController?
    weak var controller: PetSceneController?
    var onRightClick: ((NSEvent, NSView) -> Void)?
    var wantsPlaying = true
    var wantsPause = false
    private var occlusion: NSObjectProtocol?

    // 창이 화면에 보이지 않으면(다른 창에 완전히 가려짐, 다른 공간, 최소화) Metal 레이어가 합성되지 않아
    // 렌더 스레드가 다음 drawable을 기다리며 SceneKit 잠금을 쥔다. 그동안 프레임마다 자세를 쓰는 메인 스레드가
    // 그 잠금을 기다리느라 앱 전체가 버벅였다(sample로 확인, 2026-11-14). 보이지 않는 동안은 그리기와 프레임 구동을 멈춘다.
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if delegate !== renderWatch { delegate = renderWatch }
        // 다른 창에 붙으면 그 전에 그리지 않은 시간은 세지 않는다.
        controller?.restartRenderWatch()
        if let occlusion { NotificationCenter.default.removeObserver(occlusion) }
        occlusion = nil
        awaitingOcclusion = false
        if let window {
            occlusion = NotificationCenter.default.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: window, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.awaitingOcclusion = false
                    self?.refreshPlaying()
                }
            }
            // 끌기를 시작하며 방금 띄운 창으로 옮겨 왔을 때(DesktopPetController.handOff)는 창 서버가 보임 상태를 아직 계산하지 않았다.
            // 그대로 두면 들어 올리는 순간 장면이 멈췄다가 다시 돈다. 알림이 오거나 0.5초가 지날 때까지는 보이는 것으로 둔다.
            if window.isVisible, !window.occlusionState.contains(.visible) {
                awaitingOcclusion = true
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
                    guard let self, self.awaitingOcclusion else { return }
                    self.awaitingOcclusion = false
                    self.refreshPlaying()
                }
            }
        }
        refreshPlaying()
    }
    private var awaitingOcclusion = false

    // 이 뷰가 프레임을 몇 번 더 그린 뒤 한 번 부른다. 끌기를 시작하며 창을 옮길 때 누른 창에 남겨 둔 그림을 지우는 데 쓴다
    // (DesktopPetController.handOff). 옮기는 순간 이미 그리던 프레임이 있을 수 있어 기본으로 두 번을 기다린다.
    func afterFrames(_ count: Int = 2, _ action: @escaping () -> Void) {
        renderWatch.after(count, action)
        if delegate !== renderWatch { delegate = renderWatch }
    }
    // 그린 때를 기록하는 렌더러 대리자. 늘 붙여 둔다(EOLLA-333). 전에는 끌기를 시작할 때만 잠깐 붙였다(FrameWatcher).
    private let renderWatch = RenderWatch()
    // 장면 뷰가 마지막으로 한 장을 그린 때(CACurrentMediaTime). 그림이 멈췄는지 살피는 데 쓴다(PetSceneController.stall).
    var lastRender: CFTimeInterval { renderWatch.lastRender }

    func refreshPlaying() {
        // 화면 주사율에 맞춰 내보내기를 기다리지 않는다. 기다리게 두면 바탕화면 펫과 관리 창처럼 장면 둘이 함께 그려질 때
        // 렌더 스레드가 다음 drawable을 기다리며 SceneKit 잠금을 쥐고, 프레임마다 자세를 쓰는 메인 스레드가 그 잠금에 막혔다
        // (sample로 확인, 2026-11-14: 메인 스레드의 20에서 60%가 대기). 그리는 박자는 그대로 display link가 정한다.
        if let metal = layer as? CAMetalLayer, metal.displaySyncEnabled { metal.displaySyncEnabled = false }
        let shown = awaitingOcclusion || (window?.occlusionState.contains(.visible) ?? false)
        let playing = wantsPlaying && !wantsPause && shown
        if isPlaying != playing {
            isPlaying = playing
            if playing { controller?.restartRenderWatch() }
        }
        controller?.pause(wantsPause || !shown)
    }

    isolated deinit { if let occlusion { NotificationCenter.default.removeObserver(occlusion) } }

    func containsPet(at point: NSPoint) -> Bool {
        guard bounds.contains(point), let scene else { return false }
        return !hitTest(point, options: [
            .rootNode: scene.rootNode.presentation,
            .boundingBoxOnly: false,
            .ignoreHiddenNodes: true,
            // 반짝임과 사라지는 알 껍질(PetEffects.effectMask)은 누를 수 없다.
            .categoryBitMask: PetEffects.petMask,
            .searchMode: SCNHitTestSearchMode.any.rawValue
        ]).isEmpty
    }

    // 바탕화면이 아닌 곳(관리 창 무대)의 누르기와 끌기. 움직임이 문턱을 넘지 않고 떼면 onTap, 넘으면 펫을 돌린다(EOLLA-281).
    var onTap: (() -> Void)?
    var spins = false
    private var pressAt: NSPoint?
    private var spinDragging = false
    // 최근 끈 기록(시각, 누적 좌우 각도, 누적 위아래 각도). 놓을 때 마지막 0.1초 동안 간 거리로 속도를 잰다(EOLLA-291).
    // 전에는 이벤트 하나하나의 속도를 섞어 써서, 이벤트 간격이 들쭉날쭉하면 놓은 뒤 관성이 갑자기 세거나 약했다.
    private var dragTrail: [(time: TimeInterval, x: CGFloat, y: CGFloat)] = []
    private var dragTotal = CGPoint.zero
    private var lastDragAt: TimeInterval = 0
    // 한 바퀴를 끄는 데 드는 거리는 520pt쯤이다(관리 창 무대 폭과 비슷).
    private static let spinPerPoint: CGFloat = 0.012

    override func mouseDown(with event: NSEvent) {
        guard let interaction else {
            // Control 클릭은 macOS에서 우클릭과 같다.
            if let onRightClick, event.modifierFlags.contains(.control) { onRightClick(event, self); return }
            guard onTap != nil || spins else { super.mouseDown(with: event); return }
            pressAt = convert(event.locationInWindow, from: nil)
            spinDragging = false
            dragTrail = []
            dragTotal = .zero
            lastDragAt = event.timestamp
            return
        }
        guard containsPet(at: convert(event.locationInWindow, from: nil)) else {
            interaction.refreshMouseRouting()
            return
        }
        interaction.beginPress(at: NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let interaction else {
            guard let pressAt else { super.mouseDragged(with: event); return }
            if !spinDragging {
                let point = convert(event.locationInWindow, from: nil)
                guard spins, hypot(point.x - pressAt.x, point.y - pressAt.y) > 4, controller?.beginSpin() == true else { return }
                spinDragging = true
                NSCursor.closedHand.push()
            }
            // 위아래로 끌면 화면 가로축으로 돈다(EOLLA-286). deltaY는 아래로 끌 때 양수라 펫 윗면이 앞으로 넘어온다.
            let yaw = event.deltaX * Self.spinPerPoint, pitch = event.deltaY * Self.spinPerPoint
            controller?.spin(by: yaw, pitch: pitch)
            dragTotal.x += yaw
            dragTotal.y += pitch
            dragTrail.append((event.timestamp, dragTotal.x, dragTotal.y))
            dragTrail.removeAll { event.timestamp - $0.time > 0.1 }
            lastDragAt = event.timestamp
            return
        }
        interaction.drag(to: NSEvent.mouseLocation)
    }

    override func mouseUp(with event: NSEvent) {
        guard let interaction else {
            guard pressAt != nil else { super.mouseUp(with: event); return }
            pressAt = nil
            if spinDragging {
                spinDragging = false
                NSCursor.pop()
                // 멈춘 뒤에 떼면 더 돌지 않는다.
                controller?.endSpin(speed: event.timestamp - lastDragAt > 0.08 ? .zero : releaseSpeed(at: event.timestamp))
            } else {
                onTap?()
            }
            return
        }
        interaction.endPress()
    }

    // 마지막 0.1초 동안의 평균 속도(초당 라디안). 기록이 너무 짧으면(한두 이벤트) 관성을 주지 않는다.
    private func releaseSpeed(at time: TimeInterval) -> CGPoint {
        guard let first = dragTrail.first(where: { time - $0.time <= 0.1 }) else { return .zero }
        let span = CGFloat(max(time - first.time, 0))
        guard span >= 0.016 else { return .zero }
        return CGPoint(x: (dragTotal.x - first.x) / span, y: (dragTotal.y - first.y) / span)
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let interaction else {
            if let onRightClick { onRightClick(event, self) } else { super.rightMouseDown(with: event) }
            return
        }
        guard containsPet(at: convert(event.locationInWindow, from: nil)) else { return }
        interaction.trackContextMenu {
            // 메뉴 항목의 target은 약한 참조라 메뉴가 닫힐 때까지 이 객체를 붙잡아 둔다(EOLLA-249, Release 빌드의 컴파일러 경고).
            let menu = PetContextMenu(feed: { [weak interaction] in interaction?.feed($0) }, useItem: { [weak interaction] in interaction?.useItem($0) },
                                      hide: { [weak interaction] in interaction?.hide() })
            withExtendedLifetime(menu) {
                menu.pop(snacks: interaction.foods(.snack), drink: interaction.foods(.drink).first, items: interaction.menuFoods,
                         canFeed: interaction.canFeed, with: event, for: self)
            }
        }
    }
}

// 렌더 스레드에서 프레임을 그릴 때마다 불린다. 그린 때를 기록하고(PetSCNView.lastRender, EOLLA-333),
// 기다리는 일이 있으면 정한 횟수를 채운 뒤 메인 스레드에서 한 번 한다(PetSCNView.afterFrames).
// 렌더 스레드에서는 잠금 안에서 시각만 적고, 기다리는 일이 없으면 메인 스레드로 넘기지 않는다.
final class RenderWatch: NSObject, SCNSceneRendererDelegate {
    private struct State {
        var last: CFTimeInterval = 0
        var waiting = false
    }
    private nonisolated let state = OSAllocatedUnfairLock(initialState: State())
    private var remaining = 0
    private var action: (() -> Void)?

    nonisolated var lastRender: CFTimeInterval { state.withLock { $0.last } }

    func after(_ count: Int, _ action: @escaping () -> Void) {
        remaining = count
        self.action = action
        state.withLock { $0.waiting = true }
    }

    nonisolated func renderer(_ renderer: any SCNSceneRenderer, didRenderScene scene: SCNScene, atTime time: TimeInterval) {
        let now = CACurrentMediaTime()
        let waiting = state.withLock { state -> Bool in
            state.last = now
            return state.waiting
        }
        guard waiting else { return }
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated { self?.frameDrawn() }
        }
    }

    private func frameDrawn() {
        guard let action else { return }
        remaining -= 1
        guard remaining <= 0 else { return }
        self.action = nil
        state.withLock { $0.waiting = false }
        action()
    }
}

// 펫 우클릭 메뉴. 바탕화면 펫과 튜토리얼 카드(PetGuideView)가 같이 쓴다.
// 먹이: 간식은 이 펫의 종족이 먹는 음식을 하위 메뉴로 펼치고, 물은 바로 준다. 알이면 없고, 먹이를 줄 수 없을 때(PetStore.canFeed)는 꺼진다.
// 아이템: 가진 음식 아이템을 이름과 남은 개수로 펼치고 누르면 하나 먹인다(PetStore.menuFoods, useConsumable). 없거나 알이면 줄이 없다.
// 메뉴가 닫힐 때까지 popUpContextMenu가 돌아오지 않는다. 항목의 target은 약한 참조라 부르는 쪽이 withExtendedLifetime으로 이 객체를 붙잡아 둔다(EOLLA-249).
final class PetContextMenu: NSObject {
    private let feed: (String) -> Void
    private let useItem: (PetMenuFood) -> Void
    private let hide: () -> Void

    init(feed: @escaping (String) -> Void, useItem: @escaping (PetMenuFood) -> Void, hide: @escaping () -> Void) {
        self.feed = feed
        self.useItem = useItem
        self.hide = hide
    }

    func pop(snacks: [PetFood], drink: PetFood?, items: [PetMenuFood], canFeed: Bool, with event: NSEvent, for view: NSView) {
        NSMenu.popUpContextMenu(make(snacks: snacks, drink: drink, items: items, canFeed: canFeed), with: event, for: view)
    }

    func make(snacks: [PetFood], drink: PetFood?, items: [PetMenuFood], canFeed: Bool) -> NSMenu {
        let menu = NSMenu()
        if !snacks.isEmpty {
            let item = menu.addItem(withTitle: String(localized: "간식 주기"), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            for food in snacks {
                let entry = submenu.addItem(withTitle: food.localizedName, action: #selector(feedPet(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = food.id
                entry.isEnabled = canFeed
            }
            item.submenu = submenu
            item.isEnabled = canFeed
        }
        if let drink {
            let item = menu.addItem(withTitle: String(localized: "물 주기"), action: #selector(feedPet(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = drink.id
            item.isEnabled = canFeed
        }
        // 가진 음식 아이템(슈퍼푸드 등)을 이름과 남은 개수로 펼친다. 하나도 없으면 줄을 두지 않는다.
        if !items.isEmpty {
            let item = menu.addItem(withTitle: String(localized: "아이템"), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            submenu.autoenablesItems = false
            for food in items {
                let entry = submenu.addItem(withTitle: String(localized: "\(food.name) \(food.count)개"), action: #selector(usePetItem(_:)), keyEquivalent: "")
                entry.target = self
                entry.representedObject = food.grantID
                entry.isEnabled = food.usable
            }
            item.submenu = submenu
            item.isEnabled = items.contains(where: \.usable)
            menuItems = items
        }
        // 숨기기는 알도 할 수 있다. 다시 보이기는 메뉴 막대와 관리 창에서 한다.
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let hideItem = menu.addItem(withTitle: String(localized: "잠시 숨기기"), action: #selector(hidePet), keyEquivalent: "")
        hideItem.target = self
        menu.autoenablesItems = false
        return menu
    }

    @objc private func hidePet() { hide() }
    @objc private func feedPet(_ sender: NSMenuItem) { (sender.representedObject as? String).map(feed) }
    private var menuItems: [PetMenuFood] = []
    @objc private func usePetItem(_ sender: NSMenuItem) {
        guard let grant = sender.representedObject as? String, let food = menuItems.first(where: { $0.grantID == grant }) else { return }
        useItem(food)
    }
}
