import AppKit

// 메뉴 막대 아이콘은 늘 알이다(사용자 결정). 펫 얼굴은 18pt에서 로봇이나 콘센트로 읽혀서, 누구나 귀엽게 읽는 알 하나로 브랜드를 만든다.
// 18pt 캔버스에 벡터로 그린 템플릿 이미지라 모든 배율에서 선명하다. 외곽선 1.5pt로 이웃한 시스템 아이콘과 무게를 맞춘다.
// 통통한 알을 살짝 기울이고, 크기가 다른 둥근 점 셋으로 무늬를 낸다(같은 크기의 네모 점은 주사위로 읽힌다).
enum MenuBarIcon: String {
    case egg, eggReady

    var image: NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            Self.drawEgg(cracked: self == .eggReady)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityLabel
        return image
    }

    // VoiceOver가 메뉴 막대에서 지금 상태를 읽는다.
    var accessibilityLabel: String {
        self == .eggReady ? String(localized: "얼라, 부화 준비됨") : String(localized: "얼라")
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat = 1.5) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private static func drawEgg(cracked: Bool) {
        // 가운데를 축으로 왼쪽으로 8도 기울인다. 똑바로 선 알보다 통통 튀는 느낌이 난다.
        let tilt = NSAffineTransform()
        tilt.translateX(by: 9, yBy: 9)
        tilt.rotate(byDegrees: 8)
        tilt.translateX(by: -9, yBy: -9)
        tilt.concat()

        let shell = NSBezierPath()
        shell.move(to: NSPoint(x: 9, y: 16.4))
        shell.curve(to: NSPoint(x: 15.1, y: 7.4), controlPoint1: NSPoint(x: 12.9, y: 16.4), controlPoint2: NSPoint(x: 15.1, y: 11.6))
        shell.curve(to: NSPoint(x: 9, y: 1.6), controlPoint1: NSPoint(x: 15.1, y: 3.8), controlPoint2: NSPoint(x: 12.5, y: 1.6))
        shell.curve(to: NSPoint(x: 2.9, y: 7.4), controlPoint1: NSPoint(x: 5.5, y: 1.6), controlPoint2: NSPoint(x: 2.9, y: 3.8))
        shell.curve(to: NSPoint(x: 9, y: 16.4), controlPoint1: NSPoint(x: 2.9, y: 11.6), controlPoint2: NSPoint(x: 5.1, y: 16.4))
        stroke(shell)

        if cracked {
            // 부화를 기다리는 알: 위쪽을 가로지르는 금. 눌러 달라는 순간을 팝오버를 열기 전에 알린다.
            let crack = NSBezierPath()
            crack.move(to: NSPoint(x: 3.3, y: 9.6))
            for (x, y) in [(5.9, 11.4), (8.2, 9.0), (10.6, 11.4), (14.7, 9.4)] as [(CGFloat, CGFloat)] { crack.line(to: NSPoint(x: x, y: y)) }
            stroke(crack, width: 1.3)
        } else {
            for (x, y, d) in [(5.6, 9.6, 2.5), (9.9, 5.2, 1.9), (10.6, 11.3, 1.3)] as [(CGFloat, CGFloat, CGFloat)] {
                NSBezierPath(ovalIn: NSRect(x: x, y: y, width: d, height: d)).fill()
            }
        }
    }
}
