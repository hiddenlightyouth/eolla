import AppKit
import SceneKit
import simd

// 마을의 작은 알갱이들(docs/feature-village.md): 비, 눈, 꽃잎, 반딧불, 굴뚝 연기, 분수 물방울, 폭포 물보라.
// 알갱이마다 노드를 두지 않는다. 종류마다 도형 하나에 모두 담고, 자리는 그래픽 카드가 시각(clock)으로 계산한다. 그리기는 종류마다 한 번이다.
nonisolated final class VillageMotes: @unchecked Sendable {
    typealias V3 = SIMD3<Float>

    enum Kind { case rain, snow, petals, fireflies, smoke, fountain, spray }

    let node: SCNNode
    private let material = SCNMaterial()
    private let kind: Kind

    // 꼭짓점의 색 자리에 알갱이의 자리(xyz)와 박자(w)를 넣고, 자리에는 네모의 모서리만 넣는다.
    private static let head = """
    #pragma arguments
    float clock;
    float level;
    float3 shine;
    float3 eye;
    float home;
    #pragma transparent
    #pragma body
    float3 origin = _geometry.color.xyz;
    float phase = _geometry.color.w;
    float2 corner = _geometry.position.xy;
    float3 right = normalize(float3(scn_frame.inverseViewTransform[0].xyz));
    float3 up = normalize(float3(scn_frame.inverseViewTransform[1].xyz));
    float3 p = origin;
    float3 along = up;
    float size = 1.0;
    float alpha = 1.0;

    """
    // 카메라 코앞의 알갱이가 화면을 가리는 큰 네모로 보이지 않게 작고 옅게 그린다. CLOSE는 코앞에서의 크기다.
    private static let tail = """

    float near = length(p - scn_frame.inverseViewTransform[3].xyz);
    alpha *= smoothstep(9.0, 39.0, near);
    size *= mix(CLOSE, 1.0, smoothstep(12.0, 75.0, near));
    _geometry.position = float4(p + right * corner.x * size + along * corner.y * size, 1.0);
    _geometry.color = float4(TINT * shine, alpha * level);
    """

    // 카메라를 둘러싼 상자 안에서 떨어지고, 상자를 벗어나면 반대쪽에서 다시 들어온다.
    private static func shower(_ box: String, _ drift: String, sway: String, along: String) -> String {
        """
        float3 box = \(box);
        float3 drift = \(drift);
        p = origin * box + drift * clock * (0.85 + 0.3 * phase);
        p += \(sway);
        float3 rel = p - eye + box * 0.5;
        p = eye + (rel - box * floor(rel / box)) - box * 0.5;
        along = \(along);
        alpha = smoothstep(1.0, 0.72, length(p - eye) / (box.x * 0.5));
        // 큰 집 안에는 들이치지 않는다. 주인공이 안에 있으면(home) 비켜난 벽과 카메라 사이에도 내리지 않는다.
        float3 shed = abs(p - float3(\(VillageHome.center.x), \(VillageHome.center.y + VillageHome.ridge / 2), \(VillageHome.center.z))) - float3(\(VillageHome.outer.x) + home * 44.0, \(VillageHome.ridge / 2) + home * 40.0, \(VillageHome.outer.y) + home * 44.0);
        alpha *= step(0.0, max(shed.x, max(shed.y, shed.z)));
        """
    }

    private static func program(_ kind: Kind) -> (body: String, tint: Int, alpha: Float) {
        switch kind {
        case .rain:
            return (shower("float3(300.0, 200.0, 300.0)", "float3(-22.0, -260.0, 6.0)", sway: "float3(0.0)", along: "normalize(float3(0.085, 1.0, -0.023))"), 0xE6F1FA, 0.62)
        case .snow:
            return (shower("float3(280.0, 170.0, 280.0)", "float3(7.0, -24.0, 4.0)", sway: "float3(sin(clock * 0.9 + phase * 40.0), 0.0, cos(clock * 0.7 + phase * 31.0)) * 4.0", along: "up"), 0xFFFFFF, 0.95)
        case .petals:
            return ("""
            float age = fract(clock / 9.0 + phase);
            float turn = age * 11.0 + phase * 37.0;
            p.y -= age * 46.0;
            p.x += age * 16.0 + sin(turn) * 5.0;
            p.z += cos(turn * 0.8) * 4.0;
            along = normalize(up + right * sin(turn * 1.4) * 0.9);
            size = 0.75 + 0.35 * sin(turn * 1.7);
            alpha = smoothstep(0.0, 0.08, age) * smoothstep(1.0, 0.86, age);
            """, 0xFFC3D6, 1)
        case .fireflies:
            return ("""
            float slow = clock * 0.35 + phase * 60.0;
            p += float3(sin(slow) * 9.0 + sin(slow * 2.3) * 3.0, sin(slow * 1.7) * 3.0, cos(slow * 0.8) * 9.0);
            float glow = sin(clock * 1.6 + phase * 50.0);
            alpha = smoothstep(0.0, 0.7, glow);
            size = 0.7 + 0.5 * alpha;
            """, 0xF4FF9C, 1)
        case .smoke:
            return ("""
            float age = fract(clock / 7.0 + phase);
            float lump = fract(phase * 7.31);
            p += float3(age * 17.0 + sin(age * 6.0 + phase * 20.0) * 2.6, age * 42.0, age * 5.0 + cos(phase * 33.0) * 2.0 * age);
            size = (0.62 + age * 1.5) * (0.7 + 0.6 * lump);
            alpha = smoothstep(0.0, 0.1, age) * (1.0 - age) * 0.6;
            """, 0xF3F1EE, 1)
        case .fountain:
            return ("""
            float age = fract(clock / 0.9 + fract(phase * 8.0));
            float turn = floor(phase * 8.0) * 0.785398 + 0.39;
            float2 way = float2(cos(turn), sin(turn));
            p.xz += way * (11.6 + age * 6.4);
            p.y += age * 7.0 - age * age * 15.0;
            size = 1.0 - age * 0.3 + 0.2 * fract(phase * 71.0);
            alpha = 0.9 * smoothstep(1.0, 0.92, age) * smoothstep(0.0, 0.06, age);
            """, 0xD9F3FA, 1)
        case .spray:
            return ("""
            float age = fract(clock / 1.3 + phase);
            float turn = phase * 90.0;
            p += float3(sin(turn) * age * 11.0, age * 9.0 - age * age * 9.0, abs(cos(turn)) * age * 8.0);
            size = 0.8 + age * 1.2;
            alpha = (1.0 - age) * 0.7;
            """, 0xF2FCFF, 1)
        }
    }

    // spots는 알갱이마다의 자리와 박자, size는 네모의 가로와 세로다.
    init(_ kind: Kind, _ spots: [SIMD4<Float>], size: SIMD2<Float>) {
        self.kind = kind
        var positions: [V3] = [], colors: [SIMD4<Float>] = [], indices: [UInt32] = []
        for spot in spots {
            let base = UInt32(positions.count), h = size / 2
            for (x, y) in [(-1, -1), (1, -1), (1, 1), (-1, 1)] as [(Float, Float)] {
                positions.append(V3(x * h.x, y * h.y, 0))
                colors.append(spot)
            }
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        let geometry = SCNGeometry(sources: [VillageScenery.source(positions, .vertex, 3), VillageScenery.source(colors, .color, 4)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let (body, hex, alpha) = Self.program(kind), tint = VillageColor.hex(hex)
        // 물줄기와 연기는 작아지면 알알이 끊겨 보여 옅어지기만 한다.
        let close: Float = [.fountain, .spray, .smoke].contains(kind) ? 1 : 0.4
        material.lightingModel = .constant
        material.isDoubleSided = true
        material.writesToDepthBuffer = false
        material.blendMode = kind == .fireflies ? .add : .alpha
        material.transparencyMode = .aOne
        material.shaderModifiers = [.geometry: Self.head + body + Self.tail.replacingOccurrences(of: "TINT", with: "float3(\(tint.x), \(tint.y), \(tint.z))").replacingOccurrences(of: "CLOSE", with: "float(\(close))")]
        for (key, value) in [("clock", 0), ("level", alpha), ("home", 0)] as [(String, Float)] { material.setValue(NSNumber(value: value), forKey: key) }
        for (key, value) in [("eye", V3.zero), ("shine", V3(1, 1, 1))] { material.setValue(NSValue(scnVector3: SCNVector3(value)), forKey: key) }
        geometry.firstMaterial = material
        node = SCNNode(geometry: geometry)
        // 자리를 그래픽 카드가 정하므로 화면 밖이라고 빼지 않게 크기를 넉넉히 알린다.
        node.boundingBox = (SCNVector3(-6000, -6000, -6000), SCNVector3(6000, 6000, 6000))
        node.castsShadow = false
        node.renderingOrder = 20
        level = alpha
        full = alpha
    }

    // 보이는 정도(0에서 1). 비가 오기 시작하고 그칠 때 서서히 바뀐다.
    private var level: Float
    private let full: Float
    private(set) var shown: Float = 1
    func show(_ goal: Float, dt: Float) {
        shown = dt == 0 ? goal : shown + max(-dt * 0.7, min(dt * 0.7, goal - shown))
        let hidden = shown < 0.01
        if node.isHidden != hidden { node.isHidden = hidden }
        guard !hidden, abs(level - full * shown) > 0.002 else { return }
        level = full * shown
        material.setValue(NSNumber(value: level), forKey: "level")
    }

    // 둘레의 빛(선형 색). 스스로 빛나지 않으므로 노을에는 물들고 밤에는 어둡다.
    var shine = V3(1, 1, 1) { didSet { if shine != oldValue { material.setValue(NSValue(scnVector3: SCNVector3(shine)), forKey: "shine") } } }

    // home은 주인공이 큰 집 안에 있는 정도다.
    func step(_ clock: Double, eye: V3, home: Float) {
        guard !node.isHidden else { return }
        // 되풀이하는 시간이 길어도 소수점이 뭉개지지 않게 자른다. 상자를 도는 알갱이는 눈에 띄지 않는 순간에 이어진다.
        material.setValue(NSNumber(value: Float(clock.truncatingRemainder(dividingBy: 3600))), forKey: "clock")
        guard kind == .rain || kind == .snow else { return }
        material.setValue(NSValue(scnVector3: SCNVector3(eye)), forKey: "eye")
        material.setValue(NSNumber(value: home), forKey: "home")
    }
}
