import AppKit

// 메뉴 막대 아이콘은 늘 알이다(사용자 결정). 펫 얼굴은 18pt에서 로봇이나 콘센트로 읽혀서, 누구나 귀엽게 읽는 알 하나로 브랜드를 만든다.
// 18pt 캔버스에 벡터로 그린 템플릿 이미지라 모든 배율에서 선명하다. 외곽선 1.5pt로 이웃한 시스템 아이콘과 무게를 맞춘다.
// 통통한 알을 살짝 기울이고, 크기가 다른 둥근 점 셋으로 무늬를 낸다(같은 크기의 네모 점은 주사위로 읽힌다).
// 1. egg: 평소 알
// 2. eggReady: 부화를 기다리는 알. 위쪽을 가로지르는 금이 간다
// 3. away: 펫을 숨긴 동안. 위가 깨져 열린 빈 알껍데기라 "펫이 나가 있음"으로 읽힌다(피드백 13번)
// 4. asleep: 펫이 자는 동안. 무늬 점 하나를 빼고 오른쪽 위에 작은 z를 띄운다
// 새 알(문 앞 알)이 와 있으면 알을 조금 줄여 왼쪽 아래로 두고 오른쪽 위에 느낌표를 띄운다(EOLLA-251, 사용자 결정 2026-12-01).
// 관리 창을 열기 전에도 알이 온 것을 알게 한다. 자는 동안은 z 대신 느낌표다. 숨긴 동안(빈 알껍데기)은 띄우지 않는다.
enum MenuBarIcon: String {
    case egg, eggReady, away, asleep

    var image: NSImage { image(tilt: 0, lift: 0) }

    // 느낌표를 실제로 그리는지. 빈 알껍데기에는 붙이지 않는다.
    private func showsNewEgg(_ newEgg: Bool) -> Bool { newEgg && self != .away }

    // tilt는 기본 기울기(8도)에 더하는 각도(도), lift는 위로 뜬 높이(pt)다. 움직임(MenuBarMotion)이 장면마다 부른다.
    // cap은 빈 알껍데기(away)에서 깨진 윗부분이 떠난 정도다. 0이면 아직 붙어 있고(금 간 알), 1이면 다 날아가 없다.
    // 같은 모습은 한 번만 그리고 기억해 둔다. 움직이는 동안 매 장면 새로 그리지 않는다.
    func image(tilt: CGFloat, lift: CGFloat, cap: CGFloat = 1, newEgg: Bool = false) -> NSImage {
        let mark = showsNewEgg(newEgg)
        let key = "\(rawValue) \(mark) \(Int((tilt * 10).rounded())) \(Int((lift * 10).rounded())) \(Int((cap * 20).rounded()))"
        if let cached = Self.cache[key] { return cached }
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.set()
            self.draw(tilt: tilt, lift: lift, cap: cap, newEgg: mark)
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = accessibilityLabel
        Self.cache[key] = image
        return image
    }

    private static var cache: [String: NSImage] = [:]

    // VoiceOver가 메뉴 막대에서 지금 상태를 읽는다.
    var accessibilityLabel: String {
        switch self {
        case .eggReady: String(localized: "Eolla, 부화 준비됨")
        case .away: String(localized: "Eolla, 숨어 있음")
        case .asleep: String(localized: "Eolla, 자는 중")
        case .egg: String(localized: "Eolla")
        }
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat = 1.5) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private func draw(tilt: CGFloat, lift: CGFloat, cap: CGFloat, newEgg: Bool) {
        // 느낌표와 z는 기울이지 않고 제자리에 둔다. 알이 흔들려도 글자는 떨지 않는다.
        if newEgg {
            let bar = NSBezierPath()
            bar.move(to: NSPoint(x: 15.6, y: 16.9))
            bar.line(to: NSPoint(x: 15.6, y: 13.0))
            Self.stroke(bar, width: 1.7)
            NSBezierPath(ovalIn: NSRect(x: 14.75, y: 10.2, width: 1.7, height: 1.7)).fill()
        } else if self == .asleep {
            let z = NSBezierPath()
            z.move(to: NSPoint(x: 13.4, y: 16.6))
            z.line(to: NSPoint(x: 16.4, y: 16.6))
            z.line(to: NSPoint(x: 13.4, y: 13.6))
            z.line(to: NSPoint(x: 16.4, y: 13.6))
            Self.stroke(z, width: 1.1)
        }
        // 바닥 가운데를 축으로 기울인다. 알이 바닥에 놓인 채 데굴 흔들리는 느낌이 난다.
        // 자는 알과 새 알이 온 알은 z나 느낌표가 들어갈 자리를 비우도록 조금 작게 왼쪽 아래로 둔다.
        let transform = NSAffineTransform()
        transform.translateX(by: 0, yBy: lift)
        if self == .asleep || newEgg {
            transform.translateX(by: -0.6, yBy: 0)
            transform.translateX(by: 9, yBy: 1.6)
            transform.scale(by: 0.88)
            transform.translateX(by: -9, yBy: -1.6)
        }
        transform.translateX(by: 9, yBy: 9)
        transform.rotate(byDegrees: 8)
        transform.translateX(by: -9, yBy: -9)
        transform.translateX(by: 9, yBy: 1.6)
        transform.rotate(byDegrees: tilt)
        transform.translateX(by: -9, yBy: -1.6)
        transform.concat()

        if self == .away {
            // 빈 알껍데기: 아래 반쪽과 들쭉날쭉 깨진 테두리.
            let rim: [(CGFloat, CGFloat)] = [(5.0, 9.7), (7.0, 7.7), (9.0, 10.0), (11.0, 7.7), (13.0, 9.7)]
            let shell = NSBezierPath()
            shell.move(to: NSPoint(x: 2.9, y: 7.8))
            for (x, y) in rim { shell.line(to: NSPoint(x: x, y: y)) }
            shell.line(to: NSPoint(x: 15.1, y: 7.8))
            shell.curve(to: NSPoint(x: 9, y: 1.6), controlPoint1: NSPoint(x: 15.1, y: 3.8), controlPoint2: NSPoint(x: 12.5, y: 1.6))
            shell.curve(to: NSPoint(x: 2.9, y: 7.8), controlPoint1: NSPoint(x: 5.5, y: 1.6), controlPoint2: NSPoint(x: 2.9, y: 3.8))
            Self.stroke(shell)
            guard cap < 1 else { return }
            // 깨진 윗부분(뚜껑): 같은 테두리를 따라 위쪽 껍데기를 그린다. cap만큼 오른쪽 위로 뜨며 돌고, 작아지고, 옅어진다.
            NSGraphicsContext.current?.saveGraphicsState()
            let lid = NSAffineTransform()
            // 18pt 칸 밖으로 많이 나가면 잘려 보여서, 조금만 뜨고 작아지며 옆으로 굴러 떨어지듯 사라진다.
            lid.translateX(by: 9 + cap * 4, yBy: 9 + cap * 3)
            lid.rotate(byDegrees: -cap * 40)
            lid.scale(by: 1 - cap * 0.35)
            lid.translateX(by: -9, yBy: -9)
            lid.concat()
            NSColor.black.withAlphaComponent(1 - cap).set()
            let top = NSBezierPath()
            top.move(to: NSPoint(x: 15.1, y: 7.8))
            for (x, y) in rim.reversed() { top.line(to: NSPoint(x: x, y: y)) }
            top.line(to: NSPoint(x: 2.9, y: 7.8))
            top.curve(to: NSPoint(x: 9, y: 16.4), controlPoint1: NSPoint(x: 2.9, y: 11.6), controlPoint2: NSPoint(x: 5.1, y: 16.4))
            top.curve(to: NSPoint(x: 15.1, y: 7.8), controlPoint1: NSPoint(x: 12.9, y: 16.4), controlPoint2: NSPoint(x: 15.1, y: 11.6))
            Self.stroke(top)
            NSGraphicsContext.current?.restoreGraphicsState()
            return
        }

        let shell = NSBezierPath()
        shell.move(to: NSPoint(x: 9, y: 16.4))
        shell.curve(to: NSPoint(x: 15.1, y: 7.4), controlPoint1: NSPoint(x: 12.9, y: 16.4), controlPoint2: NSPoint(x: 15.1, y: 11.6))
        shell.curve(to: NSPoint(x: 9, y: 1.6), controlPoint1: NSPoint(x: 15.1, y: 3.8), controlPoint2: NSPoint(x: 12.5, y: 1.6))
        shell.curve(to: NSPoint(x: 2.9, y: 7.4), controlPoint1: NSPoint(x: 5.5, y: 1.6), controlPoint2: NSPoint(x: 2.9, y: 3.8))
        shell.curve(to: NSPoint(x: 9, y: 16.4), controlPoint1: NSPoint(x: 2.9, y: 11.6), controlPoint2: NSPoint(x: 5.1, y: 16.4))
        Self.stroke(shell)

        if self == .eggReady {
            // 부화를 기다리는 알: 위쪽을 가로지르는 금. 눌러 달라는 순간을 팝오버를 열기 전에 알린다.
            let crack = NSBezierPath()
            crack.move(to: NSPoint(x: 3.3, y: 9.6))
            for (x, y) in [(5.9, 11.4), (8.2, 9.0), (10.6, 11.4), (14.7, 9.4)] as [(CGFloat, CGFloat)] { crack.line(to: NSPoint(x: x, y: y)) }
            Self.stroke(crack, width: 1.3)
        } else {
            let dots: [(CGFloat, CGFloat, CGFloat)] = self == .asleep ? [(5.6, 9.6, 2.5), (9.9, 5.2, 1.9)] : [(5.6, 9.6, 2.5), (9.9, 5.2, 1.9), (10.6, 11.3, 1.3)]
            for (x, y, d) in dots { NSBezierPath(ovalIn: NSRect(x: x, y: y, width: d, height: d)).fill() }
        }
    }
}

// 메뉴 막대 알의 움직임. 계속 움직이지 않고 가끔만 움직인다(일하는 동안 눈에 걸리지 않게).
// 1. 평소: 60에서 120초마다 한 번 데굴 흔들린다
// 2. 부화 대기: 4에서 8초마다 움찔움찔한다
// 3. 인사나 먹이 뒤: 폴짝 한 번 뛴다
// 4. 자는 동안과 숨긴 동안: 움직이지 않는다
// 5. 움직임 줄이기에서는 움직이지 않는다
// 장면은 (기울기, 높이) 목록이고 초당 30장으로 갈아 끼운다. 그리는 그림은 MenuBarIcon이 기억해 두므로 움직이는 동안 새로 그리지 않는다.
enum MenuBarMotion {
    case wobble, shiver, hop, leave, comeBack

    // 장면마다 (기울기, 높이, 뚜껑). 뚜껑은 빈 알껍데기 그림에서만 쓴다.
    var steps: [(tilt: CGFloat, lift: CGFloat, cap: CGFloat)] {
        switch self {
        case .leave:
            // 숨길 때: 움찔한 뒤 윗부분이 톡 열려 날아가고 빈 껍데기가 남는다(0.6초).
            let shake = Self.ease([0, -5, 5, 0], steps: 2).map { ($0, CGFloat(0), CGFloat(0)) }
            let pop = Self.ease([0, 1], steps: 10).map { (CGFloat(0), CGFloat(0), $0) }
            return shake + pop
        case .comeBack:
            // 다시 보일 때: 뚜껑이 내려와 닫힌다(빈 껍데기 그림). 그 뒤에는 알로 바뀌어 폴짝 뛴다(hop).
            return Self.ease([1, 0], steps: 8).map { (CGFloat(0), CGFloat(0), $0) }
        default:
            return frames.map { ($0.tilt, $0.lift, CGFloat(1)) }
        }
    }

    var frames: [(tilt: CGFloat, lift: CGFloat)] {
        switch self {
        case .leave, .comeBack:
            return []
        case .wobble:
            return Self.ease([0, -9, 7, -5, 3, -1.5, 0], steps: 4).map { ($0, 0) }
        case .shiver:
            return Self.ease([0, -4, 4, -4, 4, -2, 0], steps: 2).map { ($0, 0) }
        case .hop:
            return Self.ease([0, 3.2, 0, 1.2, 0], steps: 4).map { (0, $0) }
        }
    }

    // 다음 움직임까지 기다릴 시간(초).
    static func pause(for icon: MenuBarIcon) -> Double {
        icon == .eggReady ? .random(in: 4...8) : .random(in: 60...120)
    }

    // 꼭짓점 사이를 부드럽게 잇는다(사인 곡선).
    private static func ease(_ keys: [CGFloat], steps: Int) -> [CGFloat] {
        var values: [CGFloat] = []
        for (from, to) in zip(keys, keys.dropFirst()) {
            for step in 0..<steps {
                let t = CGFloat(step) / CGFloat(steps)
                values.append(from + (to - from) * (1 - cos(t * .pi)) / 2)
            }
        }
        values.append(keys.last ?? 0)
        return values
    }
}

#if DEBUG
import SwiftUI
#Preview("메뉴 막대 아이콘") {
    HStack(spacing: 16) {
        ForEach([MenuBarIcon.egg, .eggReady, .away, .asleep], id: \.self) { Image(nsImage: $0.image).scaleEffect(3).frame(width: 60, height: 60) }
    }
    .padding(20)
}
#endif
