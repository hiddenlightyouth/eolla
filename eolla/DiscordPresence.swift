import Foundation
import Darwin

// 디스코드 프로필에 "얼라와 함께하는 중"을 게임 활동처럼 보여 준다(피드백 5번, Discord Rich Presence).
// 디스코드 앱이 열어 둔 로컬 소켓(사용자 임시 폴더의 discord-ipc-0에서 9)에 접속해 활동만 보낸다. 디스코드 계정이나 토큰은 쓰지 않는다.
// 쓰려면 두 가지가 필요하다(docs/feature-discord.md).
// 1. Discord Developer Portal에서 만든 애플리케이션의 ID를 clientID에 넣는다. 비어 있으면 설정에 토글이 나오지 않는다.
// 2. 앱 샌드박스가 다른 앱의 소켓 접속을 막으므로 임시 예외 entitlement가 필요하다. App Store 심사에서 거절될 수 있다.
nonisolated final class DiscordPresence: @unchecked Sendable {
    static let clientID = ""
    static var isAvailable: Bool { !clientID.isEmpty }

    private let queue = DispatchQueue(label: "dev.hidly.eolla.discord")
    private var socket: Int32 = -1
    private var lastActivity: String?

    struct Activity: Equatable {
        var details: String
        var state: String
        var startedAt: Date
    }

    // 같은 활동이면 다시 보내지 않는다. 디스코드가 꺼져 있으면 조용히 넘어가고 다음 갱신에 다시 접속한다.
    func update(_ activity: Activity?) {
        queue.async { [self] in
            let payload: Any = activity.map { activity in
                [
                    "details": activity.details,
                    "state": activity.state,
                    "timestamps": ["start": Int(activity.startedAt.timeIntervalSince1970)],
                    "assets": ["large_image": "eolla", "large_text": "eolla"]
                ] as [String: Any]
            } ?? NSNull()
            let key = activity.map { "\($0.details)|\($0.state)" } ?? "none"
            guard key != lastActivity else { return }
            guard connect() else { return }
            let frame: [String: Any] = [
                "cmd": "SET_ACTIVITY",
                "args": ["pid": Int(ProcessInfo.processInfo.processIdentifier), "activity": payload],
                "nonce": UUID().uuidString
            ]
            if send(opcode: 1, frame) { lastActivity = key } else { close() }
        }
    }

    func stop() {
        queue.async { [self] in
            if socket >= 0, lastActivity != nil {
                _ = send(opcode: 1, ["cmd": "SET_ACTIVITY", "args": ["pid": Int(ProcessInfo.processInfo.processIdentifier), "activity": NSNull()], "nonce": UUID().uuidString])
            }
            close()
            lastActivity = nil
        }
    }

    private func connect() -> Bool {
        guard socket < 0, Self.isAvailable else { return socket >= 0 }
        for index in 0..<10 {
            let path = Self.temporaryDirectory + "discord-ipc-\(index)"
            let fd = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { return false }
            var address = sockaddr_un()
            address.sun_family = sa_family_t(AF_UNIX)
            withUnsafeMutableBytes(of: &address.sun_path) { buffer in
                buffer.copyBytes(from: path.utf8.prefix(buffer.count - 1))
            }
            let connected = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
            }
            if connected == 0 {
                socket = fd
                // 첫 인사(handshake). 디스코드는 READY로 답하지만 활동만 보내므로 답은 읽고 버린다.
                guard send(opcode: 0, ["v": 1, "client_id": Self.clientID]) else { close(); return false }
                var buffer = [UInt8](repeating: 0, count: 4096)
                _ = read(fd, &buffer, buffer.count)
                return true
            }
            Darwin.close(fd)
        }
        return false
    }

    // 프레임: 작업 번호(4바이트)와 길이(4바이트, 둘 다 little endian) 뒤에 JSON.
    private func send(opcode: UInt32, _ body: [String: Any]) -> Bool {
        guard socket >= 0, let json = try? JSONSerialization.data(withJSONObject: body) else { return false }
        var data = Data()
        withUnsafeBytes(of: opcode.littleEndian) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: UInt32(json.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(json)
        let written = data.withUnsafeBytes { write(socket, $0.baseAddress, data.count) }
        return written == data.count
    }

    private func close() {
        if socket >= 0 { Darwin.close(socket) }
        socket = -1
    }

    // 디스코드가 소켓을 두는 사용자 임시 폴더. 샌드박스 안의 TMPDIR(앱 컨테이너)이 아니라 시스템의 사용자 임시 폴더다.
    private static let temporaryDirectory: String = {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        let length = confstr(_CS_DARWIN_USER_TEMP_DIR, &buffer, buffer.count)
        return length > 0 ? String(cString: buffer) : NSTemporaryDirectory()
    }()
}
