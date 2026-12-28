// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import AppKit
import SceneKit
import SwiftUI

// 마을이 보이는 관리 창 첫 화면을 PNG로. 인자: 출력 PNG. 나머지는 환경 변수로 준다.
// PET=corgi/grown(종과 단계) NAME=모찌 COUNT=15(펫 수) HOUR=11 WEATHER=rain(rain, snow, cold, hot) SIZE=1280x720 WAIT=1(그리기 전에 마을을 움직여 둘 초) READY=1(깨어날 알) GOODS=1(큰 집의 진열대에 놓일 아이템을 모두 가진 채)
@main
struct VillagePicture {
    @MainActor static func main() {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let given = ProcessInfo.processInfo.environment
        let size = (given["SIZE"] ?? "1280x720").split(separator: "x").compactMap { Double($0) }
        let names = Locale.preferredLanguages.first?.hasPrefix("ko") == true
            ? ["모찌", "콩이", "보리", "두부", "호두", "초코", "구름", "감자", "토리", "라임", "쑥이", "단추", "몽이", "후추", "자두"]
            : ["Mochi", "Bean", "Pepper", "Tofu", "Miso", "Coco", "Olive", "Biscuit", "Peanut", "Maple", "Lime", "Button", "Cloud", "Ginger", "Pickle"]
        // 공개한 종족만 쓴다. 개발 중인 종족(hidden)은 PET으로 고른 것만 나온다.
        let all = PetContent.families.flatMap(\.species)
        func pet(_ id: String, _ stage: PetStage, _ index: Int) -> PetRecord {
            let kind = PetContent.allFamilies.flatMap(\.species).first { $0.id == id }
            var pet = PetRecord(species: id)
            pet.family = PetContent.family(of: id)?.id
            pet.color = kind?.colors.flatMap { $0.isEmpty ? nil : $0[index % $0.count].id } ?? PetPalette.defaultID
            pet.hatched = stage != .egg
            pet.activeSeconds = stage == .egg ? (given["READY"] == nil ? 0 : PetRecord.hatchSeconds + 5) : stage.start + 5000
            pet.isRare = false
            pet.adoptedAt = Date().addingTimeInterval(-12 * 86400 - 600)
            pet.name = names[index % names.count]
            return pet
        }
        let lead = (given["PET"] ?? "spotty/grown").split(separator: "/").map(String.init)
        let suite = "eolla.picture.\(UUID().uuidString)"
        let store = PetStore(defaults: UserDefaults(suiteName: suite)!, startTimer: false)
        store.habitat.current = pet(lead[0], PetStage(rawValue: lead.count > 1 ? lead[1] : "grown") ?? .grown, 0)
        if let name = given["NAME"] { store.habitat.current?.name = name }
        store.habitat.collection = (1..<max(1, Int(given["COUNT"] ?? "15") ?? 15)).map { pet(all[($0 * 5 + 3) % all.count].id, .grown, $0) }
        if given["GOODS"] != nil {
            store.habitat.outfits = PetOutfits.all.map { PetOwnedOutfit(id: "o" + $0.id, item: $0.id, receivedAt: Date(), expiresAt: nil, source: "gift") }
            store.habitat.consumables = store.consumableDefinitions.map { PetOwnedConsumable(id: "c" + $0.id, item: $0.id, count: 2, receivedAt: Date(), expiresAt: nil, source: "gift") }
        }
        store.habitat.preferences.guideSeen = true
        #if DEBUG
        if let weather = given["WEATHER"] { store.debugWeather(PetWeather(rawValue: weather)) }
        #endif
        VillageGuide.Step.allCases.forEach(VillageGuide.shared.did)
        let host = VillageHost.shared
        host.hour = given["HOUR"].flatMap(Float.init) ?? 11

        // 화면 밖에 거의 투명하게 띄워 사용자 화면에 보이지 않게 한다.
        let hosting = NSHostingView(rootView: ContentView().environmentObject(store))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: size[0], height: size[1]), styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.contentView = hosting
        window.appearance = NSAppearance(named: .darkAqua)
        window.setFrameOrigin(NSPoint(x: -20000, y: -20000))
        window.alphaValue = 0.01
        window.orderFrontRegardless()
        func spin(_ seconds: Double) { autoreleasepool { RunLoop.main.run(until: Date(timeIntervalSinceNow: seconds)) } }
        let start = CACurrentMediaTime()
        func wait(_ done: () -> Bool) { while !done(), CACurrentMediaTime() - start < 60 { spin(0.02) } }
        wait { host.world != nil && host.frame?.stage?.scene != nil }
        guard let world = host.world, let view = host.frame?.stage else { print("마을이 열리지 않았습니다"); exit(1) }
        // 보이지 않는 창은 0.5초 뒤 스스로 멈춘다. 그 뒤로는 여기서 직접 움직인다(한 장면은 한 스레드만 고친다).
        wait { !view.isPlaying }
        while !world.ready || world.residentCount < store.allPets.count, CACurrentMediaTime() - start < 60 { world.step(0); spin(0.004) }
        for _ in 0..<Int((Double(given["WAIT"] ?? "1") ?? 1) * 60) { autoreleasepool { world.step(1 / 60) }; spin(0.0005) }
        wait { host.shown }
        spin(1)

        // 3D 장면은 cacheDisplay가 그리지 못하므로 따로 그려 그 자리에 얹는다. 글과 버튼은 그 위에 남는다.
        let cover = NSImageView(frame: view.bounds)
        cover.image = view.snapshot()
        cover.imageScaling = .scaleAxesIndependently
        view.addSubview(cover)
        hosting.layoutSubtreeIfNeeded()
        let frame = hosting.superview ?? hosting
        let picture = frame.bitmapImageRepForCachingDisplay(in: frame.bounds)!
        frame.cacheDisplay(in: frame.bounds, to: picture)
        try! picture.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
        VillageGuide.shared.reset()
        UserDefaults.standard.removePersistentDomain(forName: suite)
        exit(0)
    }
}
