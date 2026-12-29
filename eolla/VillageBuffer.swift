import Foundation
import Metal
import SceneKit
import simd

// 마을의 꼭짓점을 그래픽 장치의 버퍼에 바로 담는다(docs/feature-village.md).
// SCNGeometrySource(data:)로 만들면 SceneKit이 버퍼를 따로 만들면서 받은 자료도 계속 쥐고 있다. 마을은 꼭짓점이 백만 개에 가까워 그것만으로 200MB가 넘었다.
// 그래서 값을 알맞은 크기로 줄여 버퍼 하나에 담고, SceneKit이 그 버퍼를 그대로 그리게 한다.
nonisolated enum VillageBuffer {
    // 마을을 그릴 장치. 버퍼는 만든 장치에서만 쓸 수 있어 뷰(VillageSCNView)도 이 장치로 그린다. 장치가 둘인 Mac에서는 전기를 덜 쓰는 쪽을 고른다.
    static let device: (any MTLDevice)? = MTLCopyAllDevices().first { $0.isLowPower && !$0.isHeadless } ?? MTLCreateSystemDefaultDevice()

    // 펫의 꼭짓점. 무늬와 흔들림 없이 색을 같이 담는다.
    private struct Skin { let place: (Float, Float, Float); let normal: SIMD4<Int8>; let color: SIMD4<UInt16>.Packed }

    fileprivate static func fill<T>(_ count: Int, _ write: (UnsafeMutablePointer<T>) -> Void) -> (any MTLBuffer)? {
        guard count > 0, let device, let buffer = device.makeBuffer(length: count * MemoryLayout<T>.stride, options: device.hasUnifiedMemory ? .storageModeShared : .storageModeManaged) else { return nil }
        write(buffer.contents().bindMemory(to: T.self, capacity: count))
        if buffer.storageMode == .managed { buffer.didModifyRange(0..<buffer.length) }
        return buffer
    }

    // MARK: 도형

    // 도형의 모양. 색은 날씨마다 바뀌므로 따로 만든다(tints).
    struct Shape: @unchecked Sendable {
        let sources: [SCNGeometrySource]
        let element: SCNGeometryElement
        fileprivate let numbers: (buffer: any MTLBuffer, wide: Int)?
        let low: SIMD3<Float>
        let high: SIMD3<Float>

        // 버퍼로 만든 도형은 SceneKit이 크기를 알지 못하므로 직접 알려 준다. 화면 밖의 것을 거르는 데 쓴다.
        func geometry(_ colors: SCNGeometrySource? = nil, _ material: SCNMaterial) -> SCNGeometry {
            let geometry = SCNGeometry(sources: sources + (colors.map { [$0] } ?? []), elements: [element])
            geometry.boundingBox = (SCNVector3(low), SCNVector3(high))
            geometry.firstMaterial = material
            return geometry
        }

        // 도형의 한 토막(번호의 자리)만 그리는 도형. 꼭짓점은 같이 쓰고 번호만 새로 담는다. 비켜나는 물건(VillageVeil)에 쓴다.
        func part(_ range: Range<Int>, of whole: SCNGeometry, _ material: SCNMaterial) -> SCNGeometry? {
            guard let numbers, range.upperBound * numbers.wide <= numbers.buffer.length, let copy: any MTLBuffer = VillageBuffer.fill(range.count * numbers.wide, { (out: UnsafeMutablePointer<UInt8>) in
                memcpy(out, numbers.buffer.contents() + range.lowerBound * numbers.wide, range.count * numbers.wide)
            }) else { return nil }
            let geometry = SCNGeometry(sources: whole.sources, elements: [SCNGeometryElement(buffer: copy, primitiveType: .triangles, primitiveCount: range.count / 3, bytesPerIndex: numbers.wide)])
            geometry.firstMaterial = material
            return geometry
        }
    }

    // 마을의 도형. 날씨가 바뀌어도 이 버퍼는 그대로 쓴다.
    static func shape(_ vertices: [VillageVertex], _ indices: [UInt32]) -> Shape {
        let buffer = fill(vertices.count) { (out: UnsafeMutablePointer<VillageVertex.Frame>) in for index in vertices.indices { out[index] = vertices[index].frame } }
        return shape(buffer, [(.vertex, .float3, 0), (.normal, .char4Normalized, 12), (.texcoord, .float2, 16), (.texcoord, .half2, 24), (.texcoord, .uchar4Normalized, 28)], stride: MemoryLayout<VillageVertex.Frame>.stride,
                     indices, count: vertices.count) { vertices[$0].place }
    }

    // 펫의 도형.
    static func shape(positions: [SIMD3<Float>], normals: [SIMD3<Float>], colors: [SIMD4<Float>], indices: [UInt32]) -> Shape {
        let count = positions.count, stride = MemoryLayout<Skin>.stride
        let buffer = fill(count) { (out: UnsafeMutablePointer<Skin>) in
            for index in 0..<count {
                let place = positions[index]
                out[index] = Skin(place: (place.x, place.y, place.z), normal: small(normals[index]), color: fine(colors[index]))
            }
        }
        return shape(buffer, [(.vertex, .float3, 0), (.normal, .char4Normalized, 12), (.color, .ushort4Normalized, 16)], stride: stride, indices, count: count) { positions[$0] }
    }

    private static func shape(_ buffer: (any MTLBuffer)?, _ parts: [(SCNGeometrySource.Semantic, MTLVertexFormat, Int)], stride: Int, _ indices: [UInt32], count: Int, place: (Int) -> SIMD3<Float>) -> Shape {
        var low = SIMD3<Float>(repeating: .infinity), high = SIMD3<Float>(repeating: -.infinity)
        for index in 0..<count { let point = place(index); low = simd_min(low, point); high = simd_max(high, point) }
        if count == 0 { (low, high) = (.zero, .zero) }
        let sources = buffer.map { buffer in parts.map { SCNGeometrySource(buffer: buffer, vertexFormat: $0.1, semantic: $0.0, vertexCount: count, dataOffset: $0.2, dataStride: stride) } }
        let numbers = numbers(indices, vertices: count)
        let element = numbers.map { SCNGeometryElement(buffer: $0.buffer, primitiveType: .triangles, primitiveCount: indices.count / 3, bytesPerIndex: $0.wide) } ?? SCNGeometryElement(indices: [UInt16](), primitiveType: .triangles)
        return Shape(sources: sources ?? [], element: element, numbers: numbers, low: low, high: high)
    }

    // 꼭짓점이 6만 개가 안 되는 도형은 번호를 두 바이트로 적는다.
    private static func numbers(_ indices: [UInt32], vertices: Int) -> (buffer: any MTLBuffer, wide: Int)? {
        let short = vertices < 65_535
        let buffer = short ? fill(indices.count) { (out: UnsafeMutablePointer<UInt16>) in for index in indices.indices { out[index] = UInt16(truncatingIfNeeded: indices[index]) } }
            : fill(indices.count) { (out: UnsafeMutablePointer<UInt32>) in for index in indices.indices { out[index] = indices[index] } }
        return buffer.map { ($0, short ? 2 : 4) }
    }

    // 꼭짓점마다의 색(0에서 1). color가 번호마다 색을 정한다.
    static func tints(_ count: Int, _ color: (Int) -> SIMD3<Float>) -> SCNGeometrySource? {
        fill(count) { (out: UnsafeMutablePointer<SIMD4<UInt16>.Packed>) in
            for index in 0..<count { out[index] = fine(SIMD4(color(index), 1)) }
        }.map { SCNGeometrySource(buffer: $0, vertexFormat: .ushort4Normalized, semantic: .color, vertexCount: count, dataOffset: 0, dataStride: MemoryLayout<SIMD4<UInt16>.Packed>.stride) }
    }

    // MARK: 그림

    private static let queue = device?.makeCommandQueue()

    // 땅 그림과 무늬 그림. CGImage로 넘기면 Core Graphics가 바꾼 그림을 쥐고 있어 창을 여닫을 때마다 쌓이므로 바로 올린다.
    // linear면 적힌 값을 그대로 쓰고, 아니면 sRGB 색으로 읽는다. 멀리서 볼 작은 그림도 같이 만든다.
    static func picture(_ bytes: [UInt8], width: Int, height: Int, linear: Bool = false) -> (any MTLTexture)? {
        let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: linear ? .rgba8Unorm : .rgba8Unorm_srgb, width: width, height: height, mipmapped: true)
        // Intel과 AMD의 그래픽 장치는 메모리를 함께 써도 그림에는 shared를 받지 않는다.
        plan.storageMode = device?.supportsFamily(.apple1) == true ? .shared : .managed
        guard bytes.count >= width * height * 4, let texture = device?.makeTexture(descriptor: plan) else { return nil }
        bytes.withUnsafeBytes { if let start = $0.baseAddress { texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: start, bytesPerRow: width * 4) } }
        if let buffer = queue?.makeCommandBuffer(), let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            buffer.commit()
            // 그리는 줄(SceneKit)과 다른 줄이라 다 만들고 나서 넘긴다. 뒤에서 부르므로 화면은 기다리지 않는다.
            buffer.waitUntilCompleted()
        }
        return texture
    }

    // MARK: 값 줄이기

    // -1에서 1 사이의 값을 한 바이트로.
    static func small(_ value: SIMD3<Float>) -> SIMD4<Int8> {
        let scaled = simd_clamp(value, SIMD3(repeating: -1), SIMD3(repeating: 1)) * 127
        return SIMD4(Int8(scaled.x.rounded()), Int8(scaled.y.rounded()), Int8(scaled.z.rounded()), 0)
    }
    // 0에서 1 사이의 값을 두 바이트로.
    private static func fine(_ value: SIMD4<Float>) -> SIMD4<UInt16>.Packed {
        let scaled = simd_clamp(value, SIMD4(repeating: 0), SIMD4(repeating: 1)) * 65_535 + 0.5
        return (UInt16(min(65_535, scaled.x)), UInt16(min(65_535, scaled.y)), UInt16(min(65_535, scaled.z)), UInt16(min(65_535, scaled.w)))
    }
    // 두 바이트 실수. Intel Mac에는 Float16이 없어 직접 줄인다. 아주 작은 값은 0이 된다.
    static func half(_ value: Float) -> UInt16 {
        let bits = value.bitPattern, sign = UInt16((bits >> 16) & 0x8000), power = Int((bits >> 23) & 0xFF) - 112
        if power <= 0 { return sign }
        if power >= 31 { return sign | 0x7BFF }
        return sign | UInt16(power << 10) | UInt16((bits >> 13) & 0x3FF)
    }
}

nonisolated extension SIMD4<UInt16> {
    // SIMD4는 여덟 바이트에 맞춰 놓여 꼭짓점 사이에 빈자리가 생긴다. 붙여 담을 때 쓴다.
    typealias Packed = (UInt16, UInt16, UInt16, UInt16)
}
