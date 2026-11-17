import Foundation
import StoreKit
import Combine

// 유료 품종 상점(StoreKit 2). 품종마다 비소모성 상품 하나이고, 상품 id는 종족 파일의 `product`에 적는다.
// 산 품종은 App Store 거래(Transaction.currentEntitlements)가 기준이다. 켤 때 거래를 다시 읽기 전까지는 지난번 목록(UserDefaults)으로 버틴다.
// 무작위 알에서는 유료 품종이 나오지 않고, 산 사람만 상점(PetShopView)에서 골라 받는다(docs/eolla-rules.md 7절).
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

    // 모든 유료 품종: (종 id, 상품 id)
    static let catalog: [(species: String, product: String)] = PetContent.families.flatMap { family in family.species.compactMap { item in item.product.map { (item.id, $0) } } }

    // 앱이 켜질 때 한 번 부른다. 다른 기기에서 산 것, 환불, 가족 공유 변경이 오면 바로 반영한다.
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
        let ids = Self.catalog.map(\.product)
        guard !ids.isEmpty else { return }
        state = .loading
        do {
            products = Dictionary(uniqueKeysWithValues: try await Product.products(for: ids).map { ($0.id, $0) })
            state = .idle
        } catch {
            PetAnalytics.shared.log("shop_load_failed")
            PetAnalytics.shared.error("shop_load", error)
            state = .failed(String(localized: "상점을 불러오지 못했어요. 잠시 뒤에 다시 시도해 주세요."))
        }
    }

    // 산 품종을 거래 기록에서 다시 모은다. 환불된 거래(revocationDate)는 빼고, 검증된 거래만 인정한다.
    func refreshOwned() async {
        var ids = Set<String>()
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil else { continue }
            if let species = Self.catalog.first(where: { $0.product == transaction.productID })?.species { ids.insert(species) }
        }
        guard owned != ids else { return }
        owned = ids
        UserDefaults.standard.set(Array(ids).sorted(), forKey: Self.ownedKey)
    }

    // 품종 하나를 산다. 사면 true. 사용자가 취소하거나 승인을 기다리는 중(자녀 구매 요청)이면 false.
    @discardableResult
    func purchase(_ species: String) async -> Bool {
        guard let id = PetContent.species(species)?.product else { return false }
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
                state = .failed(String(localized: "구매를 확인하지 못했어요. 구매 복원을 눌러 주세요."))
            case .pending:
                PetAnalytics.shared.log("purchase_pending", event)
            case .userCancelled:
                PetAnalytics.shared.log("purchase_cancelled", event)
            @unknown default:
                break
            }
        } catch {
            PetAnalytics.shared.log("purchase_failed", event.merging(["reason": "error"]) { $1 })
            PetAnalytics.shared.error("purchase", error)
            state = .failed(String(localized: "구매하지 못했어요. 잠시 뒤에 다시 시도해 주세요."))
        }
        return false
    }

    // 구매 복원. 앱 심사에 필요하다(설정과 상점 두 곳에 둔다).
    func restore() async {
        do {
            try await AppStore.sync()
            PetAnalytics.shared.log("purchase_restored", ["owned_before": owned.count])
        } catch {
            PetAnalytics.shared.log("purchase_restore_failed")
            PetAnalytics.shared.error("purchase_restore", error)
            state = .failed(String(localized: "구매 내역을 불러오지 못했어요. 잠시 뒤에 다시 시도해 주세요."))
        }
        await refreshOwned()
    }
}
