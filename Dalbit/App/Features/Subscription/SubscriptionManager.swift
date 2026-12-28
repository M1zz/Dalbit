//
//  SubscriptionManager.swift
//  Dalbit
//
//  구독(자동 갱신) 관리자 — 파사드
//
//  StoreKit 2 엔진(상품 로드·구매·복원·권한 추적·트랜잭션 리스너·오프라인 캐시)은
//  이제 LeeoKit 의 LeeoStore 가 공용으로 담당한다. 이 파일은 그 위에 이 앱 고유의
//  로직(무료 카테고리/사운드 개수 게이트, 애널리틱스)만 얹은
//  얇은 파사드로, 기존 호출부·SubscriptionView 는 그대로 동작한다.
//

import Foundation
import Combine
import StoreKit
import LeeoKit

@MainActor
class SubscriptionManager: ObservableObject {

    /// 월 구독. ⚠️ "month" 는 App Store Connect · 기존 구독자 기기와의 계약이다 — 변경 금지.
    nonisolated static let productId = "month"
    /// 연 구독 — 월 구독과 같은 구독 그룹·같은 단계라 서로 바꿔 탈 수 있다.
    nonisolated static let yearlyProductId = "com.leeo.LullabyRecipe.pro.yearly"
    /// 평생(비소모성) — 한 번 사면 끝. 권한은 구독과 똑같이 프리미엄이다.
    nonisolated static let lifetimeProductId = "com.leeo.LullabyRecipe.pro.lifetime"
    /// 페이월이 파는 상품 — 화면 순서와 같다(월 · 연 · 평생).
    nonisolated static let productIDs = [productId, yearlyProductId, lifetimeProductId]
    /// 구독 선물(소모성). 사면 받는 사람에게 그 구독의 무료 기간(1개월 · 1년)이 App Store 오퍼 코드로 간다.
    /// 값은 같은 구독보다 20% 싸다(2026-12-15 결정). ⚠️ `productIDs` 에 넣지 않는다 — 넣으면 선물을 산 사람이 프리미엄이 된다.
    nonisolated static let monthlyGiftProductId = "com.leeo.LullabyRecipe.gift.month"
    nonisolated static let yearlyGiftProductId = "com.leeo.LullabyRecipe.gift.pro.yearly"
    /// 무료로 만들 수 있는 내 소리 개수 — 원본은 계약(`DalbitSpec.gatePolicy`).
    static let freeMaxCustomSounds = DalbitSpec.gatePolicy.freeLimits[DalbitSpec.GateKey.customSound] ?? 10
    /// 예전 '무료 사용 코드' 가 남긴 만료일 키. **읽기만 한다** — 아래 "예전 무료 사용 코드" 절 참고.
    nonisolated static let legacyPromoExpiryKey = "promoExpiryDate"
    // 무료로 개방된 사운드 카테고리 (6개 중 5개 — ASMR만 프리미엄)
    static let freeCategories: Set<SoundCategory> = [.WaterDrop, .SingingBowl, .Bird, .Rain, .Ambient]

    /// StoreKit 2 코어. 상품 로드·구매·복원·권한 판정을 공용으로 처리한다.
    private let store: LeeoStore
    private var cancellable: AnyCancellable?

    init() {
        store = LeeoStore(
            config: DalbitSpec.paywall!,
            // 개발(DEBUG) 빌드에서 실행 인자 `-devPremium` 을 줄 때만 결제 없이 프리미엄.
            // 시험은 표시 없이 켜서 실제 무료 상태(3개 한도)를 본다. App Store/TestFlight 빌드는 정상 과금.
            unlockOverride: {
                #if DEBUG
                return ProcessInfo.processInfo.arguments.contains("-devPremium") ? true : nil
                #else
                return nil
                #endif
            }
        )
        // 공용 스토어의 상태 변화를 그대로 뷰에 전파한다.
        cancellable = store.objectWillChange.sink { [weak self] in
            self?.objectWillChange.send()
            // ⚠️ `objectWillChange` 는 값이 바뀌기 **전에** 온다 — 다음 턴으로 미뤄야
            //    갱신된 isPremium 을 읽는다. 여기서 바로 읽으면 항상 한 발 늦은 값이 캐시된다.
            Task { @MainActor in self?.cachePremiumFlag() }
        }
        cachePremiumFlag()
    }

    // MARK: - 통계 지표용 캐시

    /// 사용 통계가 읽는 프리미엄 상태 캐시 키.
    ///
    /// ⚠️ 이 값은 **접근 권한**이다(구독 ∪ 예전 무료 코드의 남은 기간). 결제 지표로 쓰면 안 된다 —
    ///    아래 `didPayCacheKey` 가 결제만 담는다.
    nonisolated static let isPremiumCacheKey = "dalbit.flag.isPro"

    /// 실제로 돈을 낸 상태(구독 권한)만 담는 캐시 키.
    nonisolated static let didPayCacheKey = "dalbit.flag.isPaid"

    /// 예전 무료 사용 코드의 남은 기간으로 열린 상태만 담는 캐시 키.
    nonisolated static let compedCacheKey = "dalbit.flag.isComped"

    /// **인트로 무료 기간**으로 열린 상태만 담는 캐시 키.
    nonisolated static let trialCacheKey = "dalbit.flag.isTrial"

    /// 프리미엄 여부를 평평한 값으로 남긴다.
    ///
    /// 지표 수집(`UsageReportingService.currentMetrics`)은 백그라운드에서 도는데 이 매니저는
    /// `@MainActor` 이고 싱글톤도 아니라 거기서 직접 읽을 방법이 없다. 상태가 바뀌는 지점마다
    /// UserDefaults 에 한 줄 남겨 두면 수집 쪽이 액터를 넘지 않고도 정확한 값을 본다.
    ///
    /// **세 줄로 나눠 남기는 이유**: `isPremium` 하나로는 "돈을 냈다"와 "지금 기능이
    /// 열려 있다"를 구분할 수 없다. 허브가 유료를 셀 때 무료 코드 사용자가 결제자에
    /// 섞이면 전환율이 그대로 거짓이 된다 — 같은 실수로 다른 앱에서 신규 설치의
    /// 99%가 유료로 기록된 적이 있다.
    func cachePremiumFlag() {
        let defaults = UserDefaults.standard
        defaults.set(isPremium, forKey: Self.isPremiumCacheKey)
        defaults.set(hasActiveLegacyPromo, forKey: Self.compedCacheKey)

        // 결제와 체험은 **함께** 정해야 한다 — 아래 `currentlyInIntroOffer` 머리말 참고.
        // 거래를 훑어야 알 수 있어 비동기다. 앞의 두 줄을 막지 않는다: 스냅샷은 12시간에
        // 한 번 나가므로 한 박자 늦게 적혀도 다음 갱신에 실린다.
        let entitledNow = store.hasPro
        Task { [weak self] in
            let trial = await self?.currentlyInIntroOffer() ?? false
            let defaults = UserDefaults.standard
            defaults.set(trial, forKey: Self.trialCacheKey)
            defaults.set(entitledNow && !trial, forKey: Self.didPayCacheKey)
        }
    }

    /// 지금 **인트로 무료 기간**(첫 주 무료)으로 열려 있는가.
    ///
    /// ⚠️ 예전에는 "구독의 인트로 무료 기간은 StoreKit 권한상 결제와 구분되지 않는다"며
    ///    `flag.isTrial` 을 아예 안 보냈다. **그 전제가 틀렸다** — 유효한 거래에게
    ///    인트로 오퍼인지 물어보면 된다. 구분하지 않는 동안 체험 첫 주의 사람이 전부
    ///    `flag.isPaid` 로 들어갔고, 허브의 결제 전환율은 그만큼 부풀어 있었다.
    ///
    /// ⚠️ 그래서 `flag.isPaid` 에서 체험을 **빼야** 한다. 허브의 결제 축은 isPaid 를 먼저
    ///    보기 때문에(FeedbackStore.Entitlement.paymentKind), 빼지 않으면 isTrial 을 함께
    ///    보내도 그 사람은 "Pro 결제" 칸에 그대로 남는다.
    private func currentlyInIntroOffer() async -> Bool {
        let entitlementIDs = store.config.entitlementIDs
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  entitlementIDs.contains(transaction.productID),
                  transaction.revocationDate == nil else { continue }
            if Self.isIntroOffer(transaction) { return true }
        }
        return false
    }

    private static func isIntroOffer(_ transaction: StoreKit.Transaction) -> Bool {
        transaction.offer?.type == .introductory
    }

    // MARK: - 공개 상태 (기존 API 유지)

    /// 프리미엄 여부 = App Store 권한(또는 DEBUG 언락) 이거나, 예전 무료 사용 코드의 기간이 아직 남았거나.
    var isPremium: Bool { store.hasPro || hasActiveLegacyPromo }

    /// 팁(응원) 엔진. 프리미엄과 상관없다. 상품 로드·결제 갱신은 LeeoStore 가 맡는다.
    var tipJar: LeeoTipJar? { store.tipJar }

    /// 선물 엔진(1개월 · 1년), Spec 에 적은 순서. 화면이 따로 지켜본다 — 상품은 앱이 뜬 뒤에 온다.
    var gifts: [LeeoGiftStore] { store.gifts }

    /// 로드된 판매 상품.
    var products: [Product] { store.products }

    // MARK: - Fetch Products

    func fetchProducts() async {
        await store.loadProducts()
    }

    // MARK: - Purchase

    /// 고른 상품을 산다. `action` 은 화면의 `@Environment(\.purchase)` —
    /// 결제 시트를 띄울 창을 화면이 알아야 아이패드에서 결제가 빗나가지 않는다(2.1(b) 거절 이력).
    func purchase(_ product: Product,
                  using action: (Product) async throws -> Product.PurchaseResult) async throws {
        let succeeded = await store.purchase(product, using: action)
        if succeeded {
            AnalyticsManager.shared.log(.subscriptionPurchase(productId: product.id))
            AnalyticsManager.shared.setUserProperty("true", forName: "is_premium")
            return
        }
        // 사용자 취소는 오류가 없다(lastError == nil) → 조용히 반환.
        // 검증 실패/대기 등 오류가 있으면 기존과 동일하게 던져서 페이월이 알림을 띄우게 한다.
        if let message = store.lastError {
            throw SubscriptionError.message(message)
        }
    }

    // MARK: - Restore

    func restorePurchases() async {
        await store.restore()
        // isPremium 은 store.hasPro 로 계산되므로 별도 처리가 필요 없다.
    }

    // MARK: - Check Entitlements

    func checkEntitlements() async {
        await store.refreshEntitlements()
    }

    // MARK: - 예전 무료 사용 코드 (읽기 전용)
    //
    // 2026.50.1 까지는 앱 안 입력칸에 고정 코드를 넣으면 한 달 프리미엄이 열렸다. 그 입력칸이
    // 지침 3.1.1 로 거절돼(2026-12-09) **코드를 넣는 길은 없앴다** — 이제 프리미엄을 여는 것은
    // App Store 뿐이다(구매 · 복원 · App Store 오퍼 코드 시트).
    // ⚠️ 여기에 만료일을 **쓰는** 코드를 다시 넣지 말 것. 같은 이유로 또 거절된다.
    // 이미 코드를 쓴 사람이 쓰던 것을 잃지 않도록, 저장된 만료일까지만 그대로 읽어 준다.
    // 마지막 만료일(2027-01 초)이 지나면 이 절과 `isPremium` 의 뒤쪽 항을 지워도 된다.

    /// 예전 코드가 남긴 만료일이 아직 안 지났는가.
    nonisolated static func hasActiveLegacyPromo(defaults: UserDefaults = .standard, now: Date = Date()) -> Bool {
        guard let expiry = defaults.object(forKey: legacyPromoExpiryKey) as? Date else { return false }
        return expiry > now
    }

    var hasActiveLegacyPromo: Bool { Self.hasActiveLegacyPromo() }

    // MARK: - Helpers

    func product(_ id: String) -> Product? {
        products.first { $0.id == id }
    }

    var monthlyProduct: Product? { product(Self.productId) }
    var yearlyProduct: Product? { product(Self.yearlyProductId) }
    var lifetimeProduct: Product? { product(Self.lifetimeProductId) }

    /// 그 상품에 1주 무료 체험이 걸려 있으면 그 문구. 체험은 스토어에서 상품마다 따로 건다(지금은 연 구독).
    func trialText(for product: Product?) -> String? {
        guard let offer = product?.subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        let period = offer.period
        let oneWeek = (period.unit == .week && period.value == 1) || (period.unit == .day && period.value == 7)
        return oneWeek ? L.Subscription.freeTrialWeek.localized : nil
    }

    func isCategoryLocked(_ category: SoundCategory) -> Bool {
        if isPremium { return false }
        return !Self.freeCategories.contains(category)
    }

    /// 지금 권한(구독 ∪ 예전 무료 사용 코드의 남은 기간)을 반영한 게이트 판정기.
    /// `LeeoStore.gate` 는 구독만 알아서, 예전 코드의 기간이 남은 사람까지 보려면 여기서 만든다.
    var gate: LeeoGate {
        LeeoGate(policy: DalbitSpec.gatePolicy, hasPro: isPremium, isTrialActive: false)
    }

    func canCreateMoreSounds(currentCount: Int) -> Bool {
        gate.evaluate(DalbitSpec.GateKey.customSound, current: currentCount).isAllowed
    }
}

enum SubscriptionError: LocalizedError {
    case verificationFailed
    case message(String)

    var errorDescription: String? {
        switch self {
        case .verificationFailed:
            return L.Subscription.error.localized
        case .message(let message):
            return message
        }
    }
}
