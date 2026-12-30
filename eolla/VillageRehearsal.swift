import Foundation
import Metal
import QuartzCore
import SceneKit
import simd

// 창에 보이기 전에 화면 밖의 작은 그림판에 마을을 몇 장 그려 보는 연습(docs/feature-village.md).
// SceneKit은 재질을 처음 그릴 때 셰이더를 만드느라 40에서 120ms씩 멈춘다. 같은 재질도 옅어지면 겹치는 방식이 달라 새로 만든다. 만드는 동안에는 다른 그림까지 모두 멈추므로, 보여 준 뒤에 뒤에서 만들 수는 없다.
// 그래서 지금 보이는 것뿐 아니라 곧 나올 것(비와 눈, 별, 불티와 물방울, 음식과 옷, 옅어지는 펫과 사진기)까지 보여 주기 전에 그려 둔다. 만든 셰이더는 시스템이 디스크에 남겨 두어 다음부터는 금방 끝난다.
nonisolated final class VillageRehearsal {
    // 뷰가 그리는 방식. 하나라도 다르면 셰이더를 다시 만든다.
    struct Stage: Sendable {
        var color = MTLPixelFormat.bgra8Unorm_srgb
        var depth = MTLPixelFormat.depth32Float
        var stencil = MTLPixelFormat.invalid
        var samples = 4
    }

    private static let size = CGSize(width: 128, height: 72)
    private let renderer: SCNRenderer
    private let queue: any MTLCommandQueue
    private let pass = MTLRenderPassDescriptor()

    init?(_ scene: SCNScene, _ camera: SCNNode, on stage: Stage) {
        guard let device = VillageBuffer.device, let queue = device.makeCommandQueue() else { return nil }
        self.queue = queue
        renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        func board(_ format: MTLPixelFormat, _ samples: Int) -> (any MTLTexture)? {
            guard format != .invalid else { return nil }
            let plan = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: Int(Self.size.width), height: Int(Self.size.height), mipmapped: false)
            (plan.textureType, plan.sampleCount) = samples > 1 ? (.type2DMultisample, samples) : (.type2D, 1)
            (plan.storageMode, plan.usage) = (.private, .renderTarget)
            return device.makeTexture(descriptor: plan)
        }
        guard let color = board(stage.color, stage.samples) else { return nil }
        let depth = board(stage.depth, stage.samples), front = pass.colorAttachments[0]!
        front.texture = color
        front.loadAction = .clear
        front.storeAction = .dontCare
        if stage.samples > 1 {
            front.resolveTexture = board(stage.color, 1)
            front.storeAction = .multisampleResolve
        }
        pass.depthAttachment.texture = depth
        pass.depthAttachment.loadAction = .clear
        pass.stencilAttachment.texture = stage.stencil == stage.depth ? depth : board(stage.stencil, stage.samples)
        pass.stencilAttachment.loadAction = .clear
    }

    // 지금 장면을 한 장 그린다.
    func draw() {
        SCNTransaction.flush()
        guard let buffer = queue.makeCommandBuffer() else { return }
        renderer.render(atTime: CACurrentMediaTime(), viewport: CGRect(origin: .zero, size: Self.size), commandBuffer: buffer, passDescriptor: pass)
        buffer.commit()
        buffer.waitUntilCompleted()
    }

    // 곧 나올 것들을 카메라 앞에 조그맣게 세워 한 장 그린다. cast는 숨어 있는 것까지 그대로 한 번, faint는 옅은 모습으로 한 번 더 그린다.
    func draw(_ cast: [SCNNode], faint: [SCNNode], before camera: SCNNode, in scene: SCNScene) {
        let crowd = SCNNode(), pale = SCNNode()
        var seen: Set<String> = []
        func stand(_ roots: [SCNNode], on group: SCNNode) {
            seen = []
            for root in roots {
                root.enumerateHierarchy { node, _ in
                    guard let geometry = node.geometry, let look = Self.look(node, geometry), seen.insert(look).inserted else { return }
                    let twin = SCNNode(geometry: geometry)
                    (twin.categoryBitMask, twin.castsShadow, twin.renderingOrder) = (node.categoryBitMask, node.castsShadow, node.renderingOrder)
                    group.addChildNode(twin)
                }
            }
        }
        stand(cast, on: crowd)
        stand(faint, on: pale)
        pale.opacity = 0.5
        for group in [crowd, pale] {
            group.simdWorldTransform = camera.simdWorldTransform
            group.simdPosition += camera.simdWorldFront * 40
            group.simdScale = SIMD3(repeating: 0.002)
            scene.rootNode.addChildNode(group)
        }
        draw()
        crowd.removeFromParentNode()
        pale.removeFromParentNode()
        SCNTransaction.flush()
    }

    // 셰이더가 같은 것끼리 같은 이름. 재질의 속성만 보아서는 같은지 알 수 없어(겹치는 방식을 직접 정했는지도 갈린다) 재질이 다르면 따로 그린다.
    private static func look(_ node: SCNNode, _ geometry: SCNGeometry) -> String? {
        guard let material = geometry.firstMaterial else { return nil }
        let layout = geometry.sources.map { "\($0.semantic.rawValue) \($0.componentsPerVector) \($0.bytesPerComponent) \($0.usesFloatComponents) \($0.dataStride) \($0.dataOffset)" }
        return "\(ObjectIdentifier(material)) \(node.categoryBitMask) \(node.castsShadow) \(layout)"
    }
}
