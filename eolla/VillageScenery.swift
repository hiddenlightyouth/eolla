import AppKit
import SceneKit
import simd

// 마을의 움직이지 않는 것을 장면에 올린다: 땅, 집, 나무, 꽃, 물, 등불의 빛무리(docs/feature-village.md).
// 도형은 조각(4x4)마다 하나씩이고 재질(VillageShade)은 모두 같이 쓴다. 날씨가 바뀌면 땅 그림과 꼭짓점 색만 새로 칠하고, 시각이 바뀌면 재질의 값만 바꾼다.
nonisolated final class VillageScenery: @unchecked Sendable {
    let node = SCNNode()
    let shade: VillageShade
    let canvas: VillageCanvas
    private let halo = SCNMaterial()
    private var glare: SCNNode?
    // 색을 다시 칠할 도형들. 자리와 방향과 무늬는 처음 만든 것을 계속 쓴다.
    private struct Painted { let coat: VillageCoat; let shape: VillageBuffer.Shape; let node: SCNNode; let material: SCNMaterial }
    private var painted: [Painted] = []
    // 비켜날 물건이 담긴 도형의 차례(VillageVeil).
    private var sheets: [VillageThing.Sheet: Int] = [:]
    private(set) var look = VillageLook.clear

    init(plan: VillagePlan, look: VillageLook = .clear) {
        self.look = look
        canvas = plan.canvas
        shade = VillageShade(canvas: plan.canvas.image(look), atlas: VillageAtlas.image(), field: VillageCanvas.field(plan.terrain, lamps: plan.lamps))
        for cz in 0..<VillageTerrain.chunks {
            for cx in 0..<VillageTerrain.chunks {
                let top = SCNNode(geometry: plan.terrain.tops(cx, cz).shape.geometry(nil, shade.ground))
                top.castsShadow = false
                node.addChildNode(top)
                add(plan.terrain.sides(cx, cz, canvas: plan.canvas), shade.wall, shadow: false)
            }
        }
        for (index, mesh) in plan.props.enumerated() { add(mesh, shade.solid, shadow: true, as: .props(index)) }
        add(plan.home, shade.solid, shadow: true, as: .home)
        for mesh in plan.plants { add(mesh, shade.plant, shadow: false) }
        add(plan.glow, shade.glow, shadow: false, as: .glow)
        add(plan.isles, shade.wall, shadow: false)
        add(plan.islet, shade.wall, shadow: true)
        water(.sea(), shade.sea)
        var fresh = VillageWater.fresh(plan.terrain)
        for basin in VillageBuildings.basins { fresh.basin(VillagePlan.fountain + SIMD3(0, basin.level, 0), radius: basin.radius) }
        water(fresh, shade.fresh)
        halos(plan.halos)
    }

    private func add(_ mesh: VillageMesh, _ material: SCNMaterial, shadow: Bool, as sheet: VillageThing.Sheet? = nil) {
        guard !mesh.isEmpty else { return }
        if let sheet { sheets[sheet] = painted.count }
        let shape = mesh.shape, coat = mesh.coat
        let child = SCNNode(geometry: shape.geometry(coat.colors(look), material))
        child.castsShadow = shadow
        node.addChildNode(child)
        painted.append(Painted(coat: coat, shape: shape, node: child, material: material))
    }

    // 도형 덩어리에서 물건 하나만 떼어 다른 재질로 그리는 도형.
    func part(_ part: VillageThing.Part, _ material: SCNMaterial) -> SCNGeometry? {
        guard let item = sheets[part.sheet].map({ painted[$0] }), let whole = item.node.geometry else { return nil }
        return item.shape.part(part.range, of: whole, material)
    }

    // 날씨에 맞춘 땅 그림과 도형들. 화면 밖에서 만들어 두었다가 swap으로 한꺼번에 바꾼다.
    struct Repaint: @unchecked Sendable { let look: VillageLook; let ground: (any MTLTexture)?; let shapes: [SCNGeometry] }
    func repainted(_ look: VillageLook) -> Repaint {
        Repaint(look: look, ground: canvas.image(look), shapes: painted.map { $0.shape.geometry($0.coat.colors(look), $0.material) })
    }

    func swap(_ paint: Repaint) {
        guard paint.shapes.count == painted.count else { return }
        for (item, geometry) in zip(painted, paint.shapes) { item.node.geometry = geometry }
        shade.ground.diffuse.contents = paint.ground
        look = paint.look
    }

    // MARK: 물

    private func water(_ water: VillageWater, _ material: SCNMaterial) {
        guard !water.indices.isEmpty else { return }
        let sources = [Self.source(water.positions, .vertex, 3), Self.source(water.normals, .normal, 3), Self.source(water.traits, .color, 4), Self.source(water.coords, .texcoord, 2), Self.source(water.within, .texcoord, 2)]
        let child = SCNNode(geometry: SCNGeometry(sources: sources, elements: [SCNGeometryElement(indices: water.indices, primitiveType: .triangles)]))
        child.geometry?.firstMaterial = material
        child.castsShadow = false
        child.renderingOrder = 5
        node.addChildNode(child)
    }

    static func source<T>(_ values: [T], _ semantic: SCNGeometrySource.Semantic, _ components: Int) -> SCNGeometrySource {
        SCNGeometrySource(data: values.withUnsafeBytes { Data($0) }, semantic: semantic, vectorCount: values.count, usesFloatComponents: true,
                          componentsPerVector: components, bytesPerComponent: 4, dataOffset: 0, dataStride: MemoryLayout<T>.stride)
    }

    // MARK: 빛무리

    // 등불을 감싸는 둥근 빛. 늘 카메라를 보고, 가까이 가면 옅어진다.
    private static let face = """
    #pragma arguments
    float lamps;
    float clock;
    #pragma varyings
    float dim;
    #pragma body
    float3 center = _geometry.color.xyz;
    float wide = _geometry.color.w;
    float2 corner = _geometry.position.xy;
    float3 right = normalize(scn_frame.inverseViewTransform[0].xyz);
    float3 up = normalize(scn_frame.inverseViewTransform[1].xyz);
    float3 toward = scn_frame.inverseViewTransform[3].xyz - center;
    float away = length(toward);
    float flicker = 1.0 + 0.04 * sin(clock * 5.0 + center.x) + 0.03 * sin(clock * 8.3 + center.z);
    _geometry.position = float4(center + toward / away * 3.0 + (right * corner.x + up * corner.y) * wide * flicker, 1.0);
    out.dim = lamps * smoothstep(20.0, 90.0, away);
    _geometry.color = float4(1.0);

    """
    private static let shine = """
    #pragma varyings
    float dim;
    #pragma transparent
    #pragma body
    float ring = min(1.0, length(_surface.diffuseTexcoord - 0.5) * 2.0);
    float soft = pow(1.0 - ring, 2.4) * 0.5 + pow(1.0 - ring, 9.0) * 0.22;
    _output.color = float4(float3(1.0, 0.66, 0.30) * soft * in.dim, 0.0);

    """

    private func halos(_ spots: [SIMD4<Float>]) {
        guard !spots.isEmpty else { return }
        var positions: [SIMD3<Float>] = [], colors: [SIMD4<Float>] = [], coords: [SIMD2<Float>] = [], indices: [UInt32] = []
        for spot in spots {
            let base = UInt32(positions.count)
            for (x, y) in [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)] as [(Float, Float)] { positions.append(SIMD3(x, y, 0)); colors.append(spot); coords.append(SIMD2(x + 0.5, y + 0.5)) }
            indices += [base, base + 1, base + 2, base, base + 2, base + 3]
        }
        halo.lightingModel = .constant
        halo.isDoubleSided = true
        halo.blendMode = .add
        halo.writesToDepthBuffer = false
        halo.shaderModifiers = [.geometry: Self.face, .fragment: Self.shine]
        halo.setValue(NSNumber(value: Float(0)), forKey: "lamps")
        halo.setValue(NSNumber(value: Float(0)), forKey: "clock")
        let geometry = SCNGeometry(sources: [Self.source(positions, .vertex, 3), Self.source(colors, .color, 4), Self.source(coords, .texcoord, 2)], elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.firstMaterial = halo
        let child = SCNNode(geometry: geometry)
        child.boundingBox = (SCNVector3(-6000, -6000, -6000), SCNVector3(6000, 6000, 6000))
        child.castsShadow = false
        child.renderingOrder = 12
        node.addChildNode(child)
        glare = child
    }

    func apply(_ light: VillageLight, toward: SIMD3<Float>) {
        shade.apply(light, toward: toward)
        halo.setValue(NSNumber(value: light.lamps), forKey: "lamps")
        glare?.isHidden = light.lamps < 0.03
    }

    // 물결과 바람과 불빛을 움직인다.
    func step(_ clock: Double, _ clearing: VillageClearing) {
        shade.step(clock, clearing)
        if glare?.isHidden == false { halo.setValue(NSNumber(value: Float(clock.truncatingRemainder(dividingBy: 3600))), forKey: "clock") }
    }
}
