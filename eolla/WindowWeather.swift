import SwiftUI

// 입자마다 뷰를 만들지 않고 하나의 Canvas에 그린다.
struct WindowWeather: View {
    let weather: PetWeather?
    var calm = false
    var paused = false
    var trim = false
    @Environment(\.scenePhase) private var scenePhase
    @State private var arrived = Date()

    var body: some View {
        if weather == .rain || weather == .snow {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: paused || calm || scenePhase != .active)) { timeline in
                Canvas { context, size in
                    let time = calm ? 0 : timeline.date.timeIntervalSinceReferenceDate
                    let snow = weather == .snow
                    if trim {
                        let color = snow ? Color.white.opacity(0.85) : Color.cyan.opacity(0.5)
                        let count = max(2, Int(size.width / 12))
                        let spacing = max(0, size.width - 24) / CGFloat(count - 1)
                        for i in 0..<count {
                            let x = 12 + CGFloat(i) * spacing
                            let wave = sin(Double(i) * 2.3)
                            let settled = calm ? 1 : min(1, max(0.15, timeline.date.timeIntervalSince(arrived) / 12))
                            let height = snow ? (4 + wave * 2) * settled : 2
                            let rect = CGRect(x: x - spacing / 2 - 1, y: -height / 2, width: spacing + 2, height: height + 3)
                            context.fill(Path(ellipseIn: rect), with: .color(color))
                        }
                        if !snow, !calm {
                            for i in 0..<4 {
                                let phase = (time * 0.4 + Double(i) * 0.27).truncatingRemainder(dividingBy: 1)
                                let x = 16 + CGFloat(i) / 3 * max(0, size.width - 32)
                                let y = phase * (size.height + 12)
                                context.fill(Path(roundedRect: CGRect(x: x, y: y, width: 2, height: 7), cornerRadius: 1), with: .color(color.opacity(1 - phase)))
                            }
                        }
                    } else if !calm {
                        for i in 0..<(snow ? 44 : 60) {
                            let seed = Double(i)
                            let speed = snow ? 18 + Double(i % 5) * 3 : 210 + Double(i % 7) * 12
                            let y = (time * speed + seed * 37).truncatingRemainder(dividingBy: size.height + 24) - 12
                            let x = (seed * 137).truncatingRemainder(dividingBy: max(1, size.width)) + (snow ? sin(time + seed) * 12 : 0)
                            let rect = CGRect(x: x, y: y, width: snow ? 3 : 1, height: snow ? 3 : 12)
                            context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(snow ? .white.opacity(0.55) : .cyan.opacity(0.24)))
                        }
                    }
                }
            }
            .allowsHitTesting(false).accessibilityHidden(true)
            .onChange(of: weather) { _, _ in arrived = Date() }
        }
    }
}

extension View {
    func weatherTrim(_ weather: PetWeather?, calm: Bool, paused: Bool = false) -> some View {
        overlay { WindowWeather(weather: weather, calm: calm, paused: paused, trim: true) }
    }
}

#Preview { WindowWeather(weather: .snow).frame(width: 850, height: 610).background(.black) }
