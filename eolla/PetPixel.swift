import SwiftUI

// 돌봄 게이지(PetGauge.swift)의 도트 그림.
// 글자 하나가 점 하나이고, 마침표는 빈 점, K는 외곽선이다. 그림은 모두 직접 그렸다. 다른 게임의 그림을 가져오거나 따라 그리지 않는다.
final class PetPixel {
    private let paint: [Character: UInt32]
    private let grid: [[Character]]
    private struct Look: Hashable { let dot: Int, ink: UInt32, level: Int }
    private var made: [Look: Image] = [:]

    private init(_ paint: [Character: UInt32], _ rows: [String]) {
        self.paint = paint
        grid = rows.map(Array.init)
    }

    // dot은 점 하나의 크기(pt)다. 화면의 점과 딱 맞아떨어지게 정수로 둔다. level은 게이지에서 찬 정도다(0 빈 것, 1 반쪽, 2 찬 것).
    func image(_ dot: Int, ink: UInt32, level: Int = 2) -> Image {
        let look = Look(dot: dot, ink: ink, level: level)
        if let image = made[look] { return image }
        let image = Image(decorative: picture(dot, ink: ink, level: level), scale: 2)
        made[look] = image
        return image
    }

    // 화면 점(2배 해상도)의 크기로 칠한 그림. 작은 그림을 늘려 그리면 그리는 길에 따라 가장자리가 번진다.
    func picture(_ dot: Int, ink: UInt32, level: Int = 2) -> CGImage {
        let width = grid[0].count, height = grid.count, step = dot * 2
        let context = CGContext(data: nil, width: width * step, height: height * step, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for y in 0..<height {
            for x in 0..<width where grid[y][x] != "." {
                // 게이지의 빈 자리는 짙고, 위쪽 테두리 안쪽만 조금 밝다.
                let full = level == 2 || level == 1 && x < (width + 1) / 2, top = y == 0 || ".K".contains(grid[y - 1][x])
                let (color, alpha): (UInt32, CGFloat) = grid[y][x] == "K" ? (ink, 1) : full ? (paint[grid[y][x]] ?? ink, 1) : (top ? 0x635B55 : 0x443D39, 0.95)
                context.setFillColor(CGColor(srgbRed: CGFloat(color >> 16 & 0xFF) / 255, green: CGFloat(color >> 8 & 0xFF) / 255, blue: CGFloat(color & 0xFF) / 255, alpha: alpha))
                context.fill(CGRect(x: x * step, y: (height - 1 - y) * step, width: step, height: step))
            }
        }
        return context.makeImage()!
    }

    static let carrot = PetPixel(["O": 0xF78A2A, "o": 0xFFB754, "D": 0xD06018, "G": 0x5CB248, "g": 0x98DA68], [
        "...........K.KK.",
        "..........KgKgGK",
        "..........KGGGGK",
        "......KKK.KGGGK.",
        ".....KoooKKGGGGK",
        "....KooOOOKKgGgK",
        "....KoOOOOOOKKK.",
        "...KoODDOOOOK...",
        "...KoOOOOOODK...",
        "..KoOOOOODDK....",
        "..KoDDOODKK.....",
        ".KoOOOODK.......",
        ".KoOODKK........",
        "KoODKK..........",
        "KDKK............",
        ".K.............."
    ])
    static let drop = PetPixel(["B": 0x4098F6, "b": 0x246CD6, "c": 0x8CD0FF, "w": 0xECFAFF], [
        ".....KK.....",
        "....KccK....",
        "....KcBK....",
        "...KcBBBK...",
        "...KcBBBK...",
        "..KcBBBBBK..",
        "..KcBBBBBK..",
        ".KcBBBBBBBK.",
        ".KcBBBBBBBK.",
        "KcwBBBBBBBbK",
        "KcwBBBBBBBbK",
        "KBBwBBBBBBbK",
        "KBBBBBBBBbbK",
        ".KBBBBBBbbK.",
        "..KKbbbbKK..",
        "....KKKK...."
    ])
}

#Preview("도트 그림") {
    HStack(spacing: 16) {
        PetPixel.carrot.image(6, ink: 0x33241B)
        PetPixel.drop.image(6, ink: 0x33241B)
    }
    .padding(24).background(Color(red: 0.62, green: 0.82, blue: 0.42))
}
