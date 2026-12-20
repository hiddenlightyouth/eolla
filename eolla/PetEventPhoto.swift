import AppKit
import SwiftUI

// 관리자가 올린 이벤트 사진(EOLLA-340, docs/feature-events.md의 사진). 이벤트의 image는 "media/events/<해시 32자>.<png, jpg, webp>" 경로이고
// API 주소 뒤에 붙여 받는다(배포에서는 CloudFront가 S3에서 내보낸다). 이름이 내용 해시라 한 번 받으면 바뀌지 않으므로
// 이 Mac의 캐시 폴더에 두고 다시 받지 않는다.
//
// 사진이 안 돼도 이벤트 화면은 그대로 쓴다(AGENTS.md 코드 규칙 6). 사진을 받는 동안과 받지 못했을 때는 이벤트의 테마 그림을 그린다.
// 받기는 화면이 보일 때 뒤에서 하고, 20초 제한을 둔다. 실패한 사진은 이번 실행에서 다시 묻지 않는다.
@MainActor
final class PetEventPhotos {
    static let shared = PetEventPhotos()

    // 서버(src/images.ts)와 같은 모양만 받는다. 다른 주소를 따라가지 않는다.
    nonisolated static func valid(_ path: String) -> Bool {
        path.wholeMatch(of: #/media/events/[0-9a-f]{32}\.(png|jpg|webp)/#) != nil
    }

    // 서버는 2MB까지 받는다. 그보다 크면 우리가 올린 사진이 아니다.
    private nonisolated static let maxBytes = 3 * 1024 * 1024
    private nonisolated static let session = URLSession(configuration: .ephemeral)

    private var images: [String: NSImage] = [:]
    private var loading: [String: Task<NSImage?, Never>] = [:]
    private var failed: Set<String> = []

    private nonisolated static var folder: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appending(path: "EventPhotos", directoryHint: .isDirectory)
    }

    // 이미 메모리에 있으면 바로 준다(목록을 넘길 때 깜빡이지 않게).
    func cached(_ path: String) -> NSImage? { images[path] }

    func image(_ path: String) async -> NSImage? {
        guard Self.valid(path), !failed.contains(path) else { return nil }
        if let image = images[path] { return image }
        if let task = loading[path] { return await task.value }
        let task = Task { await Self.fetch(path) }
        loading[path] = task
        let image = await task.value
        loading[path] = nil
        if let image { images[path] = image } else { failed.insert(path) }
        return image
    }

    // 지금 목록에 없는 사진 파일을 지운다. 이벤트 목록을 새로 받은 뒤 부른다.
    func keep(_ paths: Set<String>) {
        let names = Set(paths.map { ($0 as NSString).lastPathComponent })
        images = images.filter { paths.contains($0.key) }
        guard let folder = Self.folder, let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) else { return }
        for file in files where !names.contains(file.lastPathComponent) { try? FileManager.default.removeItem(at: file) }
    }

    func debugForget() {
        images = [:]
        failed = []
        if let folder = Self.folder { try? FileManager.default.removeItem(at: folder) }
    }

    @concurrent
    private nonisolated static func fetch(_ path: String) async -> NSImage? {
        let file = folder?.appending(path: (path as NSString).lastPathComponent)
        if let file, let data = try? Data(contentsOf: file), let image = NSImage(data: data), image.isValid { return image }
        let request = URLRequest(url: PetGifts.base.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count <= maxBytes,
              let image = NSImage(data: data), image.isValid else { return nil }
        if let folder, let file {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        }
        return image
    }
}

// 사진을 받아 채워 그린다. 받기 전과 받지 못하면 fallback(테마 그림)을 그린다. 사진 위 아래쪽은 어둡게 해
// 그 위에 얹는 제목과 기간이 어떤 사진에서도 읽히게 한다(손쉬운 사용의 대비).
struct PetEventPhoto<Fallback: View>: View {
    let path: String
    let shade: Bool
    @ViewBuilder let fallback: () -> Fallback
    @State private var image: NSImage?

    init(path: String, shade: Bool, @ViewBuilder fallback: @escaping () -> Fallback) {
        self.path = path
        self.shade = shade
        self.fallback = fallback
        _image = State(initialValue: PetEventPhotos.shared.cached(path))
    }

    var body: some View {
        ZStack {
            if let image {
                Color.black
                    .overlay {
                        Image(nsImage: image).resizable().interpolation(.high).scaledToFill()
                    }
                    .clipped()
                    .overlay {
                        if shade {
                            LinearGradient(stops: [.init(color: .black.opacity(0.72), location: 0), .init(color: .black.opacity(0.25), location: 0.45), .init(color: .clear, location: 0.75)],
                                           startPoint: .bottom, endPoint: .top)
                        }
                    }
                    .transition(.opacity)
            } else {
                fallback()
            }
        }
        .accessibilityHidden(true)
        .task(id: path) {
            guard image == nil else { return }
            let loaded = await PetEventPhotos.shared.image(path)
            withAnimation(.easeOut(duration: 0.3)) { image = loaded }
        }
    }
}

#Preview {
    PetEventPhoto(path: "media/events/0123456789abcdef0123456789abcdef.png", shade: true) {
        LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom)
    }
    .frame(width: 600, height: 280)
}
