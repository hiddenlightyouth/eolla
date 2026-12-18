import Foundation
import StoreKit
import Combine

// 유료 품종 상점(StoreKit 2). 품종마다 비소모성 상품 하나이고, 상품 id는 종족 파일의 `product`에 적는다.
// 산 품종은 App Store 거래(Transaction.currentEntitlements)가 기준이다. 켤 때 거래를 다시 읽기 전까지는 지난번 목록(UserDefaults)으로 버틴다.
// 산 사람은 상점(PetShopView)에서 골라 받는다. 무료 알에서도 3% 확률로 나오지만 그것은 산 것으로 치지 않는다(docs/eolla-rules.md 7절).
// 개발 중에는 저장소 맨 위의 `eolla.storekit`을 스킴의 StoreKit Configuration으로 골라 실제 결제 없이 시험한다.
@MainActor
final class BreedShop: ObservableObject {
    static let shared = BreedShop()

    enum State: Equatable { case idle, loading, purchasing(String), failed(String) }

    // 상품 id로 찾은 App Store 상품. 가격은 `displayPrice`로 보여 준다(나라마다 다르다).
    @Published private(set) var products: [String: Product] = [:]
    // 산 품종(종 id).
    @Published private(set) var owned: Set<String>
    @Published private(set) var state: State = .idle

    private static let ownedKey = "BreedShop.owned"
    private var updates: Task<Void, Never>?
    private var productRequest: Task<Void, Never>?

    private init() {
        owned = Set(UserDefaults.standard.stringArray(forKey: Self.ownedKey) ?? [])
    }

    // 전체 해금 묶음(사용자 결정, 2026-11-18). 지금 있는 유료 품종 아홉을 한 번에 연다. 비소모성 상품 하나다.
    // 나중에 더하는 품종은 들어가지 않는다. 그래서 대상 품종을 여기에 적어 두고, 품종을 더해도 저절로 늘지 않게 한다.
    // 이미 몇 종을 산 사람에게 차액만 받을 수는 없다(App Store 앱 내 구입에 그런 기능이 없다). 상점에 그렇게 적는다.
    static let bundleProduct = "dev.hidly.eolla.breed.all"
    // 묶음에는 보이는 종족의 유료 품종이 모두 든다. 새 유료 품종을 더하면 이미 묶음을 산 사람도 바로 받는다(사용자 결정, 2026-12-17).
    // 전에는 고양이와 강아지 아홉 종을 적어 두어, 거북처럼 나중에 더한 유료 품종이 빠졌다.
    static var bundleSpecies: Set<String> { Set(PetContent.families.flatMap(\.species).filter(\.paid).map(\.id)) }
    static let bundleTag = "all"
    var bundlePrice: String? { products[Self.bundleProduct]?.displayPrice }
    // 묶음에 든 품종을 모두 가졌는지(묶음을 샀거나 하나씩 다 샀거나). 그러면 상점에서 묶음 칸을 치운다.
    var ownsBundle: Bool { Self.bundleSpecies.allSatisfy(owns) }

    // 모든 유료 품종: (종 id, 상품 id)
    static let catalog: [(species: String, product: String)] = PetContent.families.flatMap { family in family.species.compactMap { item in item.product.map { (item.id, $0) } } }

    // 상점 스위치(사용자 결정, 2026-11-18). 앱 내 구입은 승인이 늦어 1.0에서 빼고 1.1에서 상품과 함께 심사에 낸다.
    // 꺼져 있으면 StoreKit을 시작하지 않고, 위쪽 상점 버튼, 설정의 구매 복원, 도감 유료 칸의 상점 링크를 숨긴다.
    // 원격으로 켜는 방식은 숨은 기능으로 보일 수 있어 쓰지 않는다(App Store 심사 지침 2.3.1). 1.1에서 true로 바꾸고 버전을 올린다.
    static let enabled = false
    // 지금 상점을 보여 주는지. 개발 빌드에서는 디버그 창 관리자 탭의 토글로 켜 볼 수 있다(DebugAccess).
    var isOpen: Bool { Self.enabled || (debugShowShop && DebugAccess.shared.allowed) }
    @Published var debugShowShop = UserDefaults.standard.bool(forKey: "debug.showShop") {
        didSet {
            UserDefaults.standard.set(debugShowShop, forKey: "debug.showShop")
            if isOpen { start() }
        }
    }

    // 앱이 켜질 때 한 번 부른다(상점이 열려 있을 때만). 다른 기기에서 산 것, 환불, 가족 공유 변경이 오면 바로 반영한다.
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refreshOwned()
            }
        }
        Task {
            await loadProducts()
            await refreshOwned()
        }
    }

    func owns(_ species: String) -> Bool {
        if debugUnlockAll, DebugAccess.shared.allowed { return true }
        return owned.contains(species)
    }

    // 관리자(디버그 창): 유료 품종을 모두 산 것으로 본다. 실제 결제와 거래 기록은 건드리지 않는다. 개발 빌드에서만 듣는다(DebugAccess).
    @Published var debugUnlockAll = UserDefaults.standard.bool(forKey: "debug.unlockAll") {
        didSet { UserDefaults.standard.set(debugUnlockAll, forKey: "debug.unlockAll") }
    }

    func price(_ species: String) -> String? {
        PetContent.species(species)?.product.flatMap { products[$0]?.displayPrice }
    }

    func loadProducts() async {
        if let productRequest { await productRequest.value; return }
        let request = Task { await self.fetchProducts() }
        productRequest = request
        await request.value
        productRequest = nil
    }

    private func fetchProducts() async {
        let ids = Self.catalog.map(\.product) + [Self.bundleProduct]
        // 결제 창이 떠 있는 동안 다시 불러와도 진행 표시를 지우지 않는다(지우면 두 번 결제할 수 있게 된다).
        let buying: Bool
        if case .purchasing = state { buying = true } else { buying = false }
        if !buying { state = .loading }
        do {
            products = Dictionary(uniqueKeysWithValues: try await Product.products(for: ids).map { ($0.id, $0) })
            if state == .loading { state = .idle }
        } catch {
            PetAnalytics.shared.log("shop_load_failed")
            PetAnalytics.shared.error("shop_load", error)
            if !buying { state = .failed(String(localized: "상점을 불러오지 못했어요. 잠시 뒤에 다시 시도해 주세요.")) }
        }
    }

    // 산 품종을 거래 기록에서 다시 모은다. 환불된 거래(revocationDate)는 빼고, 검증된 거래만 인정한다.
    func refreshOwned() async {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil else { continue }
            if transaction.productID == Self.bundleProduct { ids.formUnion(Self.bundleSpecies) }
            if let species = Self.catalog.first(where: { $0.product == transaction.productID })?.species { ids.insert(species) }
        }
        guard owned != ids else { return }
        owned = ids
        UserDefaults.standard.set(Array(ids).sorted(), forKey: Self.ownedKey)
    }

    // 품종 하나를 산다. 사면 true. 사용자가 취소하거나 승인을 기다리는 중(자녀 구매 요청)이면 false.
    @discardableResult
    func purchase(_ species: String) async -> Bool {
        // 전체 해금 묶음은 종 자리에 bundleTag를 넘긴다.
        guard let id = species == Self.bundleTag ? Self.bundleProduct : PetContent.species(species)?.product else { return false }
        if products[id] == nil { await loadProducts() }
        guard let product = products[id] else { return false }
        state = .purchasing(species)
        defer { if state == .purchasing(species) { state = .idle } }
        // 사용 통계: 결제 창을 연 것과 결과. 금액은 Firebase가 거래(logTransaction)에서 읽는다.
        let event: [String: Any] = ["species": species, "product": id, "price": NSDecimalNumber(decimal: product.price).doubleValue, "owned": owned.count]
        PetAnalytics.shared.log("purchase_started", event)
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                PetAnalytics.shared.transaction(transaction)
                PetAnalytics.shared.log("purchase_completed", event)
                await transaction.finish()
                await refreshOwned()
                return true
            case .success(.unverified):
                PetAnalytics.shared.log("purchase_failed", event.merging(["reason": "unverified"]) { $1 })
                state = .failed(String(localized: "구입을 확인하지 못했어요. 구입 복원을 클릭해 주세요."))
            case .pending:
                PetAnalytics.shared.log("purchase_pending", event)
                // 자녀 구매 요청처럼 승인을 기다리면 실패처럼 보이지 않게 알려 준다. 승인되면 Transaction.updates가 반영한다.
                state = .failed(String(localized: "구입 승인을 기다리고 있어요. 승인되면 자동으로 열려요."))
            case .userCancelled:
                PetAnalytics.shared.log("purchase_cancelled", event)
            @unknown default:
                break
            }
        } catch {
            PetAnalytics.shared.log("purchase_failed", event.merging(["reason": "error"]) { $1 })
            PetAnalytics.shared.error("purchase", error)
            state = .failed(String(localized: "구입하지 못했어요. 잠시 뒤에 다시 시도해 주세요."))
        }
        return false
    }

    // 구매 복원. 앱 심사에 필요하다(설정과 상점 두 곳에 둔다).
    // 성공하면 true. 앞서 생긴 오류 띠는 지운다.
    @discardableResult
    func restore() async -> Bool {
        var restored = false
        do {
            try await AppStore.sync()
            restored = true
            if case .failed = state { state = .idle }
            PetAnalytics.shared.log("purchase_restored", ["owned_before": owned.count])
        } catch {
            PetAnalytics.shared.log("purchase_restore_failed")
            PetAnalytics.shared.error("purchase_restore", error)
            state = .failed(String(localized: "구입 내역을 불러오지 못했어요. 잠시 뒤에 다시 시도해 주세요."))
        }
        await refreshOwned()
        return restored
    }
}
