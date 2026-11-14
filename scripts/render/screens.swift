// 피그마와 문서용 그림 도구. 사용법은 docs/pet-development.md "그림 도구" 절.
import SwiftUI
import AppKit

// 영어와 한국어 화면 확인용. 인자: 출력 폴더
@main
struct Screens {
    @MainActor static func main() {
        _ = NSApplication.shared
        let out = CommandLine.arguments[1]
        let en = Locale.preferredLanguages.first?.hasPrefix("en") == true
        let names = en ? ["Mochi", "Bean", "Tofu"] : ["모찌", "콩이", "두부"]
        func store(_ setup: (PetStore) -> Void = { _ in }) -> PetStore {
            let s = PetStore(defaults: UserDefaults(suiteName: "eolla.screens.\(UUID().uuidString)")!, startTimer: false)
            setup(s)
            return s
        }
        func grown(_ s: PetStore, _ species: String, _ color: String, _ name: String, _ seconds: Double) {
            s.adopt(species: species, color: color, name: name)
            s.habitat.current?.activeSeconds = seconds
            s.habitat.current?.hatched = seconds >= 1800
        }
        let menu = NSSize(width: 272, height: 300)
        shoot(PetMenuView().environmentObject(store { grown($0, "cheese", "blue", names[0], 300000) }), size: menu, to: "\(out)/menu-adult.png")
        shoot(PetMenuView().environmentObject(store { grown($0, "gecko", "rose", names[1], 120000); $0.habitat.preferences.visible = false }), size: menu, to: "\(out)/menu-hidden.png")
        shoot(PetMenuView().environmentObject(store { grown($0, "gecko", "grove", names[1], 1800); $0.habitat.current?.hatched = false }), size: menu, to: "\(out)/menu-egg.png")
        shoot(PetMenuView().environmentObject(store { grown($0, "nureong", "ember", names[2], 40000) }), size: menu, to: "\(out)/menu-little.png")
        // 여러 친구: 우리 집에 쉬는 친구 둘과 문 앞에 찾아온 알.
        shoot(PetMenuView().environmentObject(store { s in
            grown(s, "nureong", "golden", names[2], 40000)
            s.habitat.resting = [PetRecord(species: "gecko", color: "flame", activeSeconds: 20000, name: names[1], hatched: true, family: "lizard"),
                                 PetRecord(species: "cheese", color: "iris", activeSeconds: 900, name: names[0], hatched: false, family: "cat")]
            s.habitat.doorEgg = PetRecord(species: "snow", color: "white", family: "cat") }), size: NSSize(width: 272, height: 400), to: "\(out)/menu-friends.png")
        shoot(PetOnboardingView().environmentObject(store()).frame(width: HabitatStyle.window.width, height: HabitatStyle.window.height).background { HabitatSurface() }, size: HabitatStyle.window, to: "\(out)/onboarding.png", wait: 6)
        let main = HabitatStyle.window
        shoot(ContentView().environmentObject(store { grown($0, "nureong", "blue", names[0], 300000) }), size: main, to: "\(out)/home-adult.png")
        shoot(ContentView().environmentObject(store { grown($0, "gecko", "grove", names[1], 1800); $0.habitat.current?.hatched = false }), size: main, to: "\(out)/home-egg.png")
        shoot(PetSettingsView().environmentObject(store { grown($0, "gecko", "grove", names[1], 5000); $0.habitat.preferences.weather = true; $0.habitat.preferences.places = true }), size: NSSize(width: 440, height: 900), to: "\(out)/settings.png")
        shoot(PetCollectionView().environmentObject(store { s in
            s.habitat.collection = [PetRecord(species: "gecko", color: "rose", activeSeconds: 300000, adoptedAt: Date().addingTimeInterval(-3456000), isRare: true, name: names[0], hatched: true, family: "lizard"), PetRecord(species: "cheese", color: "grove", activeSeconds: 300000, adoptedAt: Date().addingTimeInterval(-1728000), name: names[1], hatched: true, family: "cat")]
            grown(s, "nureong", "ocean", names[2], 120000) }), size: main, to: "\(out)/collection.png", wait: 3.5)
        shoot(PetShopView().environmentObject(store { grown($0, "nureong", "golden", names[2], 120000) }), size: main, to: "\(out)/shop.png", wait: 3.5)
        shoot(PetHelpView(), size: NSSize(width: 440, height: 700), to: "\(out)/help.png")
    }
}