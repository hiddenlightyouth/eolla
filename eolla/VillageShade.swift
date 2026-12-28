import AppKit
import Metal
import SceneKit
import simd

// 마을의 재질과 셰이더(docs/feature-village.md). 펫의 재질은 여기 없다. 펫은 꾸미지 않은 재질 하나로 그리고 조명만 따로 준다(VillageStudio).
// 하늘에서 내려오는 빛과 땅에서 되비치는 빛을 나눠 그늘이 푸르고 부드럽게 보이고, 풀과 잎은 바람에 흔들리고,
// 등불은 땅과 벽을 실제로 물들이고, 물은 깊이와 물가를 따라 색과 거품이 달라진다.
// 등불을 점광원으로 두지 않고 자리마다의 밝기를 그림 한 장(VillageCanvas.field)에서 찾아본다. 등불이 몇 개든 그리는 값이 같다.
nonisolated final class VillageShade: @unchecked Sendable {
    typealias V3 = SIMD3<Float>

    // 땅(그림을 입힌다), 땅의 옆면과 먼 섬, 단단한 것(집, 나무), 바람에 흔들리는 얇은 것(풀, 꽃), 빛나는 창, 바다, 민물.
    let ground = SCNMaterial()
    let wall = SCNMaterial()
    let solid = SCNMaterial()
    let plant = SCNMaterial()
    let glow = SCNMaterial()
    let sea = SCNMaterial()
    let fresh = SCNMaterial()
    private var all: [SCNMaterial] { [ground, wall, solid, plant, glow, sea, fresh] }

    // MARK: 셰이더

    // 바람. 넓게 지나가는 바람결 위에 잔떨림을 얹는다. 주인공이 지나가는 자리의 풀은 옆으로 눕는다.
    private static let wind = """
    #pragma arguments
    float clock;
    float breeze;
    float3 hero;
    #pragma varyings
    float leafy;
    float drowned;
    float upright;
    float piece;
    float3 place;
    #pragma body
    float swing = _geometry.texcoords[1].x;
    out.place = _geometry.position.xyz;
    // 큰 집의 도형에는 흔들림 자리에 조각의 번호가 음수로 적혀 있다(VillageMesh.mark).
    out.piece = max(0.0, -swing);
    out.leafy = _geometry.texcoords[1].y;
    out.drowned = 0.0;
    out.upright = _geometry.normal.y > 0.99 ? 1.0 : 0.0;
    if (swing > 0.0) {
        float3 p = _geometry.position.xyz;
        float gust = sin(clock * 0.55 + p.x * 0.011 + p.z * 0.016) * 0.5 + 0.5;
        float flutter = sin(clock * 2.3 + p.x * 0.19 + p.z * 0.13) * 0.55 + sin(clock * 4.1 + p.x * 0.41 - p.z * 0.23) * 0.2;
        float2 push = (float2(0.9, 0.35) * gust + float2(1.0, 0.6) * flutter * (0.3 + gust * 0.7)) * breeze;
        float2 away = p.xz - hero.xz;
        float near = length(away);
        push += away / max(near, 0.5) * (1.0 - smoothstep(2.0, 11.0, near)) * step(abs(p.y - hero.y), 12.0) * step(swing, 1.4) * 1.5;
        _geometry.position.xz += push * swing;
        _geometry.position.y -= dot(push, push) * swing * 0.1;
    }

    """
    private static let bed = """
    #pragma varyings
    float leafy;
    float drowned;
    float upright;
    #pragma body
    out.leafy = 0.0;
    out.drowned = _geometry.texcoords[1].x;
    out.upright = 0.0;

    """

    // 하늘빛, 되비친 빛, 등불. SceneKit의 사방 빛(펫이 받는 것)은 빼고 여기서 따로 셈한다.
    // 넓은 구름 그늘이 천천히 지나간다. 구름 그늘은 SceneKit의 빛 전체에 곱해지는 ambientOcclusion으로 넣고 사방의 빛은 따로 되돌린다.
    // 얇은 풀잎은 뒤에서 보아도 땅처럼 위를 보고 빛을 받는다. 창문과 등불은 lamps만큼 빛나고, 불꽃(leafy)은 낮에도 빛난다.
    // 큰 집의 방 안(homely)은 하늘과 해 대신 늘 따뜻한 불빛을 고르게 받고, 구석으로 갈수록 조금 어둡다.
    private static func surface(thin: Bool = false, lit: Bool = false, homely: Bool = false) -> String { """
    #pragma arguments
    \(homely ? "float3 roomGlow;" : "")
    float clock;
    float lamps;
    float veil;
    float3 flatGlow;
    float3 skyGlow;
    float3 earthGlow;
    float3 lampTint;
    float3 sunTint;
    texture2d<float> field;
    #pragma varyings
    float leafy;
    float drowned;
    float upright;
    #pragma declaration
    float villageHash(float2 p) { p = fract(p * float2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
    float villageNoise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(villageHash(i), villageHash(i + float2(1.0, 0.0)), f.x), mix(villageHash(i + float2(0.0, 1.0)), villageHash(i + float2(1.0, 1.0)), f.x), f.y);
    }
    #pragma body
    constexpr sampler villageSampler(filter::linear, address::clamp_to_edge);
    float3 villageAt = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
    \(thin ? "if (in.upright > 0.5 && dot(_surface.normal, scn_frame.viewTransform[1].xyz) < 0.0) _surface.normal = -_surface.normal;" : "")
    float3 villageUp = normalize((scn_frame.inverseViewTransform * float4(_surface.normal, 0.0)).xyz);
    float4 villageField = field.sample(villageSampler, villageAt.xz / 768.0 + 0.5);
    float3 villageDome = mix(earthGlow, skyGlow, villageUp.y * 0.5 + 0.5);
    float villageLamp = villageField.r * lamps * exp(-max(0.0, villageAt.y - 44.0) / 22.0) * (0.72 + 0.28 * villageUp.y);
    float2 villageDrift = villageAt.xz * 0.0052 - float2(clock * 0.012, clock * 0.005);
    float villageCloud = smoothstep(0.54, 0.74, villageNoise(villageDrift) * 0.68 + villageNoise(villageDrift * 2.7 + 5.0) * 0.32) * veil;
    _surface.ambientOcclusion = 1.0 - villageCloud;
    float3 villageShine = villageDome * (1.0 - villageCloud * 0.35) - flatGlow * (1.0 - villageCloud) + lampTint * villageLamp;
    if (in.drowned > 0.5) {
        // 물 밑에 일렁이는 빛.
        float2 cell = floor(villageAt.xz) * 0.09;
        float web = abs(villageNoise(cell + float2(clock * 0.11, clock * 0.06)) - villageNoise(cell * 1.3 - float2(clock * 0.09, clock * 0.05)));
        villageShine += sunTint * (1.0 - smoothstep(0.015, 0.075, web)) * 0.34 * step(villageAt.y, 12.0);
    }
    \(lit ? "villageShine += float3(1.16, 1.0, 0.80) * max(lamps * 1.05, in.leafy * (1.05 + 0.12 * sin(clock * 9.0 + villageAt.y) + 0.08 * sin(clock * 14.3 + villageAt.x)));" : "")
    \(homely ? """
    \(VillageHome.shader("roomGap", at: "villageAt"))
    if (min(roomGap.x, min(roomGap.y, roomGap.z)) > 0.0) {
        float3 roomFace = abs(villageUp);
        float3 roomNook = mix(smoothstep(-1.0, 15.0, roomGap), float3(1.0), step(0.5, roomFace));
        float roomLit = dot(roomFace, float3(0.93, villageUp.y > 0.0 ? 1.0 : 0.86, 0.97)) * (0.8 + 0.2 * roomNook.x * roomNook.y * roomNook.z);
        _surface.ambientOcclusion = 1.0;
        villageShine = \(lit ? "max(villageShine, roomGlow)" : "roomGlow") * roomLit - flatGlow;
    }
    """ : "")
    _surface.emission.rgb += _surface.diffuse.rgb * villageShine;

    """ }
    // 얇은 잎은 뒤에서 드는 빛도 머금는다.
    private static func light(homely: Bool = false) -> String { """
    #pragma varyings
    float leafy;
    float drowned;
    float upright;
    float3 place;
    #pragma body
    float villageFacing = dot(_surface.normal, _light.direction);
    float villageWrap = in.leafy * 0.6;
    float villageLit = max(0.0, (villageFacing + villageWrap) / (1.0 + villageWrap));
    \(homely ? VillageHome.shader("villageRoom", at: "in.place") + "\nvillageLit *= step(min(villageRoom.x, min(villageRoom.y, villageRoom.z)), 0.0);" : "")
    _lightingContribution.diffuse += _light.intensity.rgb * villageLit;

    """ }
    // 해 쪽의 먼 풍경은 햇빛에 물든다. 주인공을 가린 것은 그 둘레만 점점이 비치고, 카메라가 들어선 큰 물건은 통째로, 큰 집은 막는 벽만 비켜난다(VillageClearing).
    // 표면 셰이더와 한 함수 안에 들어가므로 이름이 겹치면 안 된다. 물은 sunWay를 표면 셰이더에서 이미 받는다.
    private static func fragment(cut: Bool = false, wet: Bool = false) -> String {
        "#pragma arguments\n" + (wet ? "" : "float3 sunWay;\n") + """
        float3 sunHaze;
        \(cut ? "float3 hero;\nfloat4 watcher;\nfloat cutting;\nfloat3 house;\nfloat3 houseHalf;\nfloat gone;\nfloat nearby;\nfloat4 walls;\nfloat stand;\n#pragma varyings\nfloat piece;" : "")
        #pragma body
        float3 hazeEye = scn_frame.inverseViewTransform[3].xyz;
        float3 hazeSpot = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
        float3 hazeRay = hazeSpot - hazeEye;
        float hazeFar = length(hazeRay);
        hazeRay /= hazeFar;
        float hazeGlare = pow(max(0.0, dot(hazeRay, normalize(sunWay * float3(1.0, 0.35, 1.0)))), 5.0) * smoothstep(60.0, 900.0, hazeFar);
        _output.color.rgb = mix(_output.color.rgb, sunHaze * _output.color.a, hazeGlare * 0.5);

        """ + (cut ? """
        float3 cutLine = hero - hazeEye;
        float cutReach = length(cutLine);
        float cutAlong = dot(hazeSpot - hazeEye, cutLine / cutReach);
        float cutOff = length(hazeSpot - hazeEye - cutLine / cutReach * cutAlong);
        float cutFade = (1.0 - smoothstep(cutting, cutting + 6.0, cutOff)) * (1.0 - smoothstep(cutReach - nearby * 0.67, cutReach - nearby * 0.29, cutAlong));
        // 카메라 코앞의 기둥과 잎도 비운다. 큰 집은 비우지 않는다.
        int cutPiece = int(in.piece + 0.5);
        float cutNear = cutPiece > 0 ? 0.0 : 1.0 - smoothstep(nearby * 0.375, nearby, hazeFar);
        float3 cutRoom = abs(hazeSpot - house) - houseHalf;
        float cutHouse = gone * step(max(cutRoom.x, max(cutRoom.y, cutRoom.z)), 0.0);
        // 큰 집은 막는 벽과 살림만 비운다. 차례는 VillageHome.Piece와 같다.
        cutHouse = max(cutHouse, cutPiece == 0 || cutPiece > 5 ? 0.0 : cutPiece == 5 ? stand : walls[clamp(cutPiece - 1, 0, 3)]);
        uint2 cutPixel = uint2(in.fragmentPosition.xy) % 4;
        const float cutBayer[16] = { 0.03, 0.53, 0.16, 0.66, 0.78, 0.28, 0.91, 0.41, 0.22, 0.72, 0.09, 0.59, 0.97, 0.47, 0.84, 0.34 };
        // 큰 집 안에서는 그림자를 그릴 때(눈이 해에 있을 때) 비우지 않는다. 벽이 비켜나도 방 안의 펫에게 해가 들지 않는다.
        if (max(cutFade, max(cutNear, cutHouse)) > cutBayer[cutPixel.y * 4 + cutPixel.x] && (watcher.w < 0.5 || distance(hazeEye, watcher.xyz) < 1.0)) discard_fragment();

        """ : "")
    }

    // 물. 무늬는 두 칸짜리 네모로 끊어 블록 세상과 어울리게 한다.
    private static let pour = """
    #pragma varyings
    float4 pool;
    float2 flow;
    float2 within;
    #pragma body
    out.pool = _geometry.color;
    out.flow = _geometry.texcoords[0];
    out.within = _geometry.texcoords[1];
    _geometry.color = float4(1.0);

    """
    private static let water = """
    #pragma arguments
    float clock;
    float lamps;
    float open;
    float3 flatGlow;
    float3 skyGlow;
    float3 lampTint;
    float3 horizon;
    float3 zenith;
    float3 sunWay;
    float3 sunTint;
    texture2d<float> field;
    #pragma varyings
    float4 pool;
    float2 flow;
    float2 within;
    #pragma declaration
    float villageHash(float2 p) { p = fract(p * float2(0.1031, 0.1030)); p += dot(p, p.yx + 33.33); return fract((p.x + p.y) * p.x); }
    float villageNoise(float2 p) {
        float2 i = floor(p), f = fract(p);
        f = f * f * (3.0 - 2.0 * f);
        return mix(mix(villageHash(i), villageHash(i + float2(1.0, 0.0)), f.x), mix(villageHash(i + float2(0.0, 1.0)), villageHash(i + float2(1.0, 1.0)), f.x), f.y);
    }
    #pragma transparent
    #pragma body
    constexpr sampler villageSampler(filter::linear, address::clamp_to_edge);
    float3 villageAt = (scn_frame.inverseViewTransform * float4(_surface.position, 1.0)).xyz;
    float3 villageEye = scn_frame.inverseViewTransform[3].xyz;
    float3 villageRay = villageAt - villageEye;
    float villageFar = length(villageRay);
    villageRay /= villageFar;
    float2 spot = villageAt.xz / 768.0 + 0.5;
    float4 here = field.sample(villageSampler, spot);
    float rim = max(abs(spot.x - 0.5), abs(spot.y - 0.5)), outside = step(0.499, rim);
    // 깊이를 적은 그림이 끝나는 곳에서 얕은 물빛이 곧은 금으로 끊기지 않게, 끝으로 갈수록 깊은 바다로 넘긴다.
    float depth = mix(in.pool.x, max(here.g, smoothstep(0.452, 0.498, rim)), open);
    // 민물의 물가. 칸(네 칸짜리 기둥)마다 뭍에 닿은 변과 귀퉁이를 적어 두었다(VillageWater.fresh).
    float2 bankAt = in.within;
    int sides = int(in.pool.y + 0.5), nooks = int(in.pool.w + 0.5);
    float bank = 9.0;
    if (sides & 1) bank = min(bank, bankAt.x);
    if (sides & 2) bank = min(bank, 4.0 - bankAt.x);
    if (sides & 4) bank = min(bank, bankAt.y);
    if (sides & 8) bank = min(bank, 4.0 - bankAt.y);
    if (nooks & 1) bank = min(bank, length(bankAt));
    if (nooks & 2) bank = min(bank, length(bankAt - float2(4.0, 0.0)));
    if (nooks & 4) bank = min(bank, length(bankAt - float2(0.0, 4.0)));
    if (nooks & 8) bank = min(bank, length(bankAt - 4.0));
    float shore = mix(bank * 3.5, max(here.b, outside) * 64.0, open);
    float near = 1.0 - smoothstep(180.0, 760.0, villageFar);
    float2 cell = floor(in.flow / 1.5) * 1.5;
    float3 color;
    float alpha;
    float3 shine = float3(0.0);
    if (in.pool.z > 0.5) {
        // 떨어지는 물줄기.
        float down = in.flow.y;
        float streak = villageNoise(float2(floor(in.flow.x) * 0.8, floor(down) * 0.13 - clock * 3.4));
        float foam = smoothstep(0.42, 0.62, streak) * 0.75 + smoothstep(in.pool.w - 4.5, in.pool.w, floor(down)) * 0.7 + (1.0 - smoothstep(0.0, 2.0, down)) * 0.5;
        color = mix(float3(0.24, 0.62, 0.80), float3(0.93, 0.99, 1.0), min(1.0, foam));
        alpha = 0.86 + 0.14 * min(1.0, foam);
    } else {
        float2 drift = float2(clock * 0.10, clock * 0.06);
        float a = villageNoise(cell * 0.052 + drift), b = villageNoise(cell * 0.071 - drift * 0.9 + 7.0);
        float line = (1.0 - smoothstep(0.012, 0.05, abs(a - b))) * near;
        float3 shallow = float3(0.42, 0.86, 0.80), middle = float3(0.12, 0.58, 0.74), deep = float3(0.035, 0.33, 0.62);
        color = mix(shallow, middle, smoothstep(0.02, 0.42, depth));
        color = mix(color, deep, smoothstep(0.4, 1.0, depth) * mix(0.35, 1.0, open));
        alpha = mix(0.42, 0.97, smoothstep(0.0, mix(1.1, 0.62, open), depth));
        color += line * mix(0.10, 0.16, open) * float3(0.8, 1.0, 1.0);
        alpha = min(1.0, alpha + line * 0.12);
        // 물가에 밀려왔다 물러나는 거품과 뒤따르는 물결.
        float wobble = villageNoise(cell * 0.045 + 3.0);
        float edge = shore - mix(0.6, 2.4, open) - mix(0.4, 2.2, open) * sin(clock * 0.8 + wobble * 9.0);
        float foam = 1.0 - smoothstep(0.0, mix(1.0, 2.0, open), edge);
        float roll = fract(shore / 20.0 + clock * 0.055 + wobble * 0.3);
        foam = max(foam, smoothstep(0.0, 0.03, roll) * (1.0 - smoothstep(0.08, 0.13, roll)) * (1.0 - smoothstep(12.0, 30.0, shore)) * step(0.34, villageNoise(cell * 0.09 + drift)) * 0.8 * open);
        color = mix(color, float3(0.94, 1.0, 1.0), foam * 0.88);
        alpha = max(alpha, foam * 0.9);
        // 비스듬히 볼수록 하늘이 비친다.
        float3 lean = normalize(float3((a - 0.5) * 0.30 * near, 1.0, (b - 0.5) * 0.30 * near));
        float3 bounce = reflect(villageRay, lean);
        float grazing = pow(1.0 - max(0.0, -villageRay.y), 3.0);
        float3 mirror = mix(horizon, zenith, smoothstep(0.02, 0.6, bounce.y));
        color = mix(color, mirror, grazing * 0.62 * (1.0 - foam));
        alpha = max(alpha, grazing * 0.92);
        // 물결마다 부서지는 햇빛과 달빛. 가까이서는 큰 얼룩이 되지 않게 더 잘게 부순다.
        float glitter = pow(max(0.0, dot(bounce, sunWay)), 90.0) * step(mix(0.72, 0.52, smoothstep(60.0, 280.0, villageFar)), villageNoise(cell * 0.33 + clock * 0.55)) * 1.4;
        float spark = step(0.9965, villageHash(floor(in.flow / 2.0) + floor(clock * 1.6) * 17.0)) * near * (1.0 - smoothstep(0.0, 0.25, foam)) * 0.7;
        shine = sunTint * (glitter + spark);
    }
    _surface.diffuse = float4(color, 1.0);
    _surface.transparent = float4(1.0, 1.0, 1.0, alpha);
    _surface.emission.rgb += color * (skyGlow - flatGlow + lampTint * here.r * lamps * 0.8) + shine;

    """

    // MARK: 재질

    init(canvas: (any MTLTexture)?, atlas: (any MTLTexture)?, field: (any MTLTexture)?) {
        for material in [ground, wall, solid, plant, glow] {
            material.lightingModel = .lambert
            material.diffuse.contents = material === ground ? canvas : atlas
            material.diffuse.magnificationFilter = .nearest
            material.diffuse.minificationFilter = .linear
            material.diffuse.mipFilter = .linear
            material.diffuse.maxAnisotropy = 8
        }
        plant.isDoubleSided = true
        ground.shaderModifiers = [.geometry: Self.bed, .surface: Self.surface(), .fragment: Self.fragment()]
        // 언덕은 카메라가 피하므로 비치지 않게 둔다. 집과 나무만 비친다.
        wall.shaderModifiers = [.geometry: Self.wind, .surface: Self.surface(), .lightingModel: Self.light(), .fragment: Self.fragment()]
        solid.shaderModifiers = [.geometry: Self.wind, .surface: Self.surface(homely: true), .lightingModel: Self.light(homely: true), .fragment: Self.fragment(cut: true)]
        plant.shaderModifiers = [.geometry: Self.wind, .surface: Self.surface(thin: true), .lightingModel: Self.light(), .fragment: Self.fragment()]
        glow.shaderModifiers = [.geometry: Self.wind, .surface: Self.surface(lit: true, homely: true), .fragment: Self.fragment(cut: true)]
        for material in [sea, fresh] {
            material.lightingModel = .lambert
            material.diffuse.contents = NSColor.white
            material.blendMode = .alpha
            material.transparencyMode = .aOne
            material.writesToDepthBuffer = false
            material.shaderModifiers = [.geometry: Self.pour, .surface: Self.water, .fragment: Self.fragment(wet: true)]
        }
        fresh.isDoubleSided = true
        let map = SCNMaterialProperty(contents: field as Any)
        for material in all {
            material.setValue(map, forKey: "field")
            for key in ["clock", "breeze", "lamps", "open", "cutting", "gone", "stand", "nearby", "veil"] { material.setValue(NSNumber(value: Float(0)), forKey: key) }
            for key in ["hero", "house", "houseHalf", "flatGlow", "skyGlow", "earthGlow", "lampTint", "sunTint", "sunHaze", "sunWay", "horizon", "zenith", "roomGlow"] { material.setValue(NSValue(scnVector3: SCNVector3(0, 1, 0)), forKey: key) }
        }
        clear(VillageClearing())
        sea.setValue(NSNumber(value: Float(1)), forKey: "open")
        breeze(1)
    }

    private func set(_ value: V3, _ key: String) { let boxed = NSValue(scnVector3: SCNVector3(value)); for material in all { material.setValue(boxed, forKey: key) } }
    private func set(_ value: Float, _ key: String, _ materials: [SCNMaterial]) { let boxed = NSNumber(value: value); for material in materials { material.setValue(boxed, forKey: key) } }

    // 하루의 빛을 모든 재질에 옮긴다. toward는 해나 달이 있는 쪽이다.
    func apply(_ light: VillageLight, toward: V3) {
        let beam = VillageColor.linear(light.beam) * light.power, dome = light.dome, horizon = VillageColor.linear(light.horizon)
        set(light.soft, "flatGlow")
        // 밤에는 마을을 펫보다 조금 어둡게 두어 등불과 펫이 도드라지게 한다.
        let hush = 1 - 0.26 * light.stars
        set(dome * V3(1, 1.03, 1.09) * hush, "skyGlow")
        // 땅에서 되비치는 빛은 따뜻한 풀빛이다.
        set((dome * V3(0.8, 0.78, 0.66) + beam * V3(0.13, 0.12, 0.07)) * hush, "earthGlow")
        set(V3(1, 0.60, 0.24) * 1.05, "lampTint")
        set(0.24 * (1 - light.veil) * (1 - 0.5 * light.stars), "veil", [ground, wall, solid, plant])
        set(beam, "sunTint")
        // 하늘의 지평선이 물드는 만큼만(VillageSky) 물들인다. 해가 약할 때와 달밤에 그대로 두면 바다 끝만 허옇게 떠 하늘과 금이 간다.
        set(VillageColor.mix(horizon, VillageColor.linear(light.beam), (0.5 - 0.42 * light.stars) * min(1, light.power * 1.3)), "sunHaze")
        set(toward, "sunWay")
        set(horizon, "horizon")
        set(VillageColor.linear(light.sky), "zenith")
        set(light.lamps, "lamps", all)
        // 방 안은 낮에는 밝은 햇살빛, 밤에는 등불빛이다.
        set(VillageColor.mix(V3(1.02, 0.97, 0.90), V3(0.94, 0.74, 0.50), light.lamps), "roomGlow")
    }

    // 바람의 세기. 움직임을 줄이면 0이다.
    func breeze(_ amount: Float) { set(amount, "breeze", [wall, solid, plant, glow]) }

    // 프레임마다 바꾸는 값.
    func step(_ clock: Double, _ clearing: VillageClearing) {
        set(Float(clock.truncatingRemainder(dividingBy: 3600)), "clock", all)
        clear(clearing)
    }

    private func clear(_ clearing: VillageClearing) {
        for material in [solid, glow] {
            for (key, value) in [("hero", clearing.hero), ("house", clearing.middle), ("houseHalf", clearing.half)] { material.setValue(NSValue(scnVector3: SCNVector3(value)), forKey: key) }
        }
        set(clearing.hole, "cutting", [solid, glow])
        set(clearing.gone, "gone", [solid, glow])
        set(clearing.stand, "stand", [solid, glow])
        set(clearing.near, "nearby", [solid, glow])
        let walls = NSValue(scnVector4: SCNVector4(clearing.walls)), watcher = NSValue(scnVector4: SCNVector4(clearing.watcher))
        for material in [solid, glow] {
            material.setValue(walls, forKey: "walls")
            material.setValue(watcher, forKey: "watcher")
        }
    }
}

// 카메라 앞에서 비워 보일 것. 주인공을 가린 것에는 hero 둘레만큼 구멍을 내고(hole은 반지름, -6이면 닫힌다), 카메라가 들어선 풍차와 벌집은 통째로 비킨다(gone은 0에서 1).
nonisolated struct VillageClearing: Sendable {
    var hero = SIMD3<Float>(0, -999, 0)
    // 카메라의 자리와, 주인공이 큰 집 안에 있는지(w가 1).
    var watcher = SIMD4<Float>.zero
    var hole: Float = -6
    var middle = SIMD3<Float>(0, -999, 0)
    var half = SIMD3<Float>(repeating: 1)
    var gone: Float = 0
    // 카메라 코앞으로 치는 거리. 작은 펫을 가까이서 볼수록 짧다.
    var near: Float = 24
    // 큰 집의 조각마다 비켜난 정도(0에서 1). walls는 북, 남, 서, 동 차례이고 stand는 진열대와 책상이다(VillageHome.Piece). 지붕은 비켜나지 않는다.
    var walls = SIMD4<Float>.zero
    var stand: Float = 0
}
