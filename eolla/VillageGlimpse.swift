import AppKit
import SceneKit

// 창을 닫을 때 남겨 두는 마을의 마지막 모습(docs/feature-village.md). 다시 열면 마을을 짓는 동안 이 그림이 바로 보이고, 다들 그 자리에서 이어진다.
// 짓는 동안 하늘빛만 보이면 화면이 덜 뜬 것 같다(사용자 의견, 2026-12-29). 이 Mac의 캐시에만 두고, 없거나 지금과 맞지 않으면 하늘빛이 보인다.
nonisolated struct VillageGlimpse: Codable, Sendable {
    // 언제의 모습인지. hero는 주인공의 겉모습(VillageCaster.key), place는 다들 있던 자리다.
    struct Memo: Codable, Sendable {
        var stamp = UUID()
        let hero: String
        let look: VillageLook
        let hour: Float
        let place: VillageWorld.Place

        // 지금 열어도 그때와 같아 보이는지. 주인공이 바뀌었거나 날씨가 다르거나 해가 넘어갔으면 아니다.
        func fits(_ folk: VillageFolk, look: VillageLook, hour: Float) -> Bool {
            place.id == folk.id && hero == VillageCaster.key(folk.modelID, folk.color, folk.rare) && self.look == look
                && VillageLight.at(hour: self.hour, look: look).near(VillageLight.at(hour: hour, look: look), within: 0.09)
        }
    }
    let memo: Memo
    let picture: Data

    // 검사(scripts/check-village.swift)는 다른 폴더를 쓴다.
    nonisolated(unsafe) static var folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "Village", directoryHint: .isDirectory)
    private static var file: URL? { folder?.appending(path: "last.plist") }
    private static let queue = DispatchQueue(label: "eolla.village.glimpse", qos: .userInitiated)

    // 마지막으로 남긴 것.
    static func last() -> VillageGlimpse? { file.flatMap { try? Data(contentsOf: $0) }.flatMap { try? PropertyListDecoder().decode(VillageGlimpse.self, from: $0) } }

    // 창에 띄울 그림. 그리는 순간에 풀지 않게 여기서 다 푼다.
    var image: CGImage? {
        CGImageSourceCreateWithData(picture as CFData, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary) }
    }

    // 더는 그리지 않는 마을을 뒤에서 한 장 그려 남긴다. size는 창에 그리던 점의 수다. 창을 닫는 손을 붙잡지 않는다.
    static func keep(_ world: VillageWorld, _ memo: Memo, size: CGSize) {
        queue.async {
            autoreleasepool {
                guard let file, let folder, let picture = draw(world, size) else { return }
                let encoder = PropertyListEncoder()
                encoder.outputFormat = .binary
                guard let data = try? encoder.encode(VillageGlimpse(memo: memo, picture: picture)) else { return }
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try? data.write(to: file, options: .atomic)
            }
        }
    }
    // 앱을 끄기 전에 다 남길 때까지 기다린다. 수십 ms면 끝난다.
    static func finish() { queue.sync {} }

    // 이름표는 그리지 않는다. 다시 열면 비키는 자리가 달라 두 겹으로 보인다.
    private static func draw(_ world: VillageWorld, _ size: CGSize) -> Data? {
        guard size.width > 1, size.height > 1 else { return nil }
        world.bare()
        let scale = min(1, 2560 / size.width), renderer = SCNRenderer(device: VillageBuffer.device, options: nil)
        renderer.scene = world.scene
        renderer.pointOfView = world.camera
        let image = renderer.snapshot(atTime: CACurrentMediaTime(), with: CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded()), antialiasingMode: .multisampling4X)
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil).flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .jpeg, properties: [.compressionFactor: 0.84]) }
    }
}
