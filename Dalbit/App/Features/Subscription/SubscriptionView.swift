//
//  SubscriptionView.swift
//  Dalbit
//
//  Paywall UI for subscription
//

import SwiftUI
import StoreKit
import LeeoKit

struct SubscriptionView: View {

    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @Environment(\.purchase) private var purchaseAction
    /// 고른 줄의 상품 ID — 처음엔 연 구독.
    @State private var pickedID = SubscriptionManager.yearlyProductId
    @State private var isPurchasing = false
    @State private var showError = false
    @State private var errorMessage = ""

    // 무료 사용 코드 입력
    @State private var showPromoField = false
    @State private var promoInput = ""
    @State private var promoResult: PromoResult?

    // App Store 오퍼 코드(구독 할인·무료 기간 코드) — 애플 시트로 받는다.
    @State private var showOfferCodeSheet = false

    private enum PromoResult {
        case success(expiry: Date)
        case invalid
    }

    // 법적 링크 (App Store 가이드라인 3.1.2 필수)
    private let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    private let privacyPolicyURL = URL(string: "https://m1zz.github.io/Dalbit/privacy.html")!

    var body: some View {
        ZStack {
            ScreenBackground()

            VStack(spacing: 0) {
                // Close button
                HStack {
                    Spacer()
                    Button(action: { dismiss() }) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundColor(DS.Colors.textTertiary)
                            .frame(width: 44, height: 44)
                    }
                    .padding(.trailing, DS.Spacing.md)
                    .padding(.top, DS.Spacing.sm)
                    .accessibilityLabel(L.A11y.closeButton.localized)
                }

                ScrollView {
                    VStack(spacing: DS.Spacing.xxl) {
                        // Header
                        headerSection()

                        // Feature comparison
                        featureComparison()

                        // Price & subscribe
                        purchaseSection()

                        // Restore
                        Button(action: {
                            Task {
                                await subscriptionManager.restorePurchases()
                                if subscriptionManager.isPremium {
                                    dismiss()
                                }
                            }
                        }) {
                            Text(L.Subscription.restore.localized)
                                .font(DS.Font.subhead())
                                .foregroundColor(DS.Colors.textSecondary)
                                .underline()
                        }

                        // App Store 오퍼 코드 — App Store Connect 에서 만든 구독 코드(할인·무료 기간)를 쓰는 곳.
                        // 아래 '무료 사용 코드'(앱 자체 코드)와 다르다: 이쪽은 애플이 검증하고 결제가 따라온다.
                        Button(action: { showOfferCodeSheet = true }) {
                            Label(L.Subscription.offerCode.localized, systemImage: "giftcard")
                                .font(DS.Font.subhead())
                                .foregroundColor(DS.Colors.textSecondary)
                        }
                        .accessibilityIdentifier("subscription.offerCode")

                        // 무료 사용 코드 입력
                        promoCodeSection()

                        // 법적 고지 및 약관/개인정보 링크
                        legalSection()
                            .padding(.bottom, DS.Spacing.xxxl)
                    }
                    .padding(.horizontal, DS.Spacing.screen)
                }
            }
            .dsConstrainedWidth()
        }
        .alert(L.Subscription.error.localized, isPresented: $showError) {
            Button("OK") {}
        } message: {
            Text(errorMessage)
        }
        .offerCodeRedemption(isPresented: $showOfferCodeSheet) { result in
            Task { @MainActor in
                switch result {
                case .success:
                    // 코드가 열어 준 구독이 거래로 들어온다 — 권한을 다시 읽고, 열렸으면 닫는다.
                    await subscriptionManager.checkEntitlements()
                    if subscriptionManager.isPremium {
                        AccessibilityNotification.Announcement(L.Subscription.offerCodeRedeemed.localized).post()
                        dismiss()
                    }
                case .failure(let error):
                    Log.store.failure("오퍼 코드 시트 실패: \(error.localizedDescription)")
                    errorMessage = error.localizedDescription
                    showError = true
                }
            }
        }
        .trackScreen("Subscription")
        .onAppear {
            AnalyticsManager.shared.log(.subscriptionView)
        }
    }

    // MARK: - Header

    @ViewBuilder
    private func headerSection() -> some View {
        VStack(spacing: DS.Spacing.md) {
            ZStack {
                Circle()
                    .fill(DS.Colors.accentSoft)
                    .frame(width: 100, height: 100)

                Image(systemName: "crown.fill")
                    .font(.system(size: 48))
                    .foregroundColor(DS.Colors.accent)
            }

            Text(L.Subscription.title.localized)
                .font(DS.Font.largeTitle().weight(.bold))
                .foregroundColor(DS.Colors.textPrimary)
                .multilineTextAlignment(.center)

            Text(L.Subscription.description.localized)
                .font(DS.Font.callout())
                .foregroundColor(DS.Colors.textSecondary)
                .multilineTextAlignment(.center)
        }
        .padding(.top, DS.Spacing.md)
    }

    // MARK: - Feature Comparison

    @ViewBuilder
    private func featureComparison() -> some View {
        VStack(spacing: DS.Spacing.md) {
            // Free tier
            tierCard(
                title: L.Subscription.freeTier.localized,
                icon: "person.fill",
                color: DS.Colors.textSecondary,
                features: [
                    (L.Subscription.freeSoundsLimit.localized, true),
                    (L.Subscription.freeCategoriesLimit.localized, true),
                    (L.Subscription.unlimitedSounds.localized, false),
                    (L.Subscription.allCategories.localized, false)
                ]
            )

            // Premium tier
            tierCard(
                title: L.Subscription.premiumTier.localized,
                icon: "crown.fill",
                color: DS.Colors.accent,
                features: [
                    (L.Subscription.unlimitedSounds.localized, true),
                    (L.Subscription.allCategories.localized, true),
                    (L.Subscription.freeSoundsLimit.localized, true),
                    (L.Subscription.freeCategoriesLimit.localized, true)
                ],
                highlighted: true
            )
        }
    }

    @ViewBuilder
    private func tierCard(
        title: String,
        icon: String,
        color: Color,
        features: [(String, Bool)],
        highlighted: Bool = false
    ) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(color)
                Text(title)
                    .font(DS.Font.headline().weight(.bold))
                    .foregroundColor(DS.Colors.textPrimary)
            }

            ForEach(features.indices, id: \.self) { index in
                let feature = features[index]
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: feature.1 ? "checkmark.circle.fill" : "xmark.circle")
                        .font(.system(size: 16))
                        .foregroundColor(feature.1 ? DS.Colors.success : DS.Colors.textTertiary)
                    Text(feature.0)
                        .font(DS.Font.subhead())
                        .foregroundColor(feature.1 ? DS.Colors.textPrimary : DS.Colors.textTertiary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .fill(highlighted ? DS.Colors.accentSoft : DS.Colors.surface)
                .shadow(color: DS.Shadow.card.color, radius: DS.Shadow.card.radius, x: 0, y: DS.Shadow.card.y)
                .overlay(
                    highlighted ?
                    RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                        .stroke(DS.Colors.accent, lineWidth: 1.5)
                    : nil
                )
        )
    }

    // MARK: - Purchase Section

    /// 월 · 연 · 평생 세 줄. 줄을 누르면 고르기만 하고, 사는 것은 아래 단추 하나다.
    @ViewBuilder
    private func purchaseSection() -> some View {
        VStack(spacing: DS.Spacing.sm) {
            if let monthly = subscriptionManager.monthlyProduct {
                VStack(spacing: DS.Spacing.xs) {
                    LeeoOptionRow(title: L.Subscription.monthlyTitle.localized,
                                  detail: subscriptionManager.trialText,
                                  price: L.Subscription.priceFormat.localized.replacingOccurrences(of: "{price}", with: monthly.displayPrice),
                                  selected: pickedProduct?.id == monthly.id) { pickedID = monthly.id }
                    if let yearly = subscriptionManager.yearlyProduct {
                        LeeoOptionRow(title: LeeoLadderText.yearly,
                                      price: String(format: LeeoLadderText.perYearFormat, yearly.displayPrice),
                                      selected: pickedProduct?.id == yearly.id) { pickedID = yearly.id }
                    }
                    if let lifetime = subscriptionManager.lifetimeProduct {
                        LeeoOptionRow(title: LeeoLadderText.lifetime,
                                      detail: lifetimeWorth,
                                      price: lifetime.displayPrice,
                                      selected: pickedProduct?.id == lifetime.id) { pickedID = lifetime.id }
                    }
                }

                Button(action: buyPicked) {
                    HStack(spacing: DS.Spacing.xs) {
                        if isPurchasing {
                            ProgressView()
                                .tint(DS.Colors.onAccent)
                        } else {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 16))
                            Text(pickedID == SubscriptionManager.lifetimeProductId
                                 ? L.Subscription.buyLifetime.localized
                                 : L.Subscription.subscribe.localized)
                                .font(DS.Font.headline().weight(.bold))
                        }
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(isPurchasing)
                .accessibilityIdentifier("subscription.buy")
            } else {
                VStack(spacing: DS.Spacing.sm) {
                    ProgressView()
                        .tint(DS.Colors.accent)

                    Text(L.Subscription.loadingProducts.localized)
                        .font(DS.Font.caption())
                        .foregroundColor(DS.Colors.textTertiary)

                    Button(action: {
                        Task {
                            await subscriptionManager.fetchProducts()
                        }
                    }) {
                        Text(L.Subscription.retry.localized)
                            .font(DS.Font.subhead().weight(.medium))
                            .foregroundColor(DS.Colors.accent)
                    }
                }
                .padding()
            }
        }
    }

    /// 고른 상품. 처음엔 연 구독 — 연 구독이 아직 안 보이면 월 구독.
    private var pickedProduct: Product? {
        subscriptionManager.product(pickedID)
            ?? subscriptionManager.yearlyProduct
            ?? subscriptionManager.monthlyProduct
    }

    /// 평생 줄의 한 줄 — "연 구독 N년치, 한 번만 내면 끝" (2년치가 안 되면 말하지 않는다).
    private var lifetimeWorth: String? {
        guard let yearly = subscriptionManager.yearlyProduct?.price,
              let lifetime = subscriptionManager.lifetimeProduct?.price, yearly > 0 else { return nil }
        let years = Int(NSDecimalNumber(decimal: lifetime / yearly).doubleValue.rounded(.down))
        return years >= 2 ? String(format: LeeoLadderText.lifetimeWorthFormat, years) : nil
    }

    private func buyPicked() {
        guard let product = pickedProduct else { return }
        isPurchasing = true
        Task {
            do {
                try await subscriptionManager.purchase(product) { try await purchaseAction($0) }
                if subscriptionManager.isPremium {
                    dismiss()
                }
            } catch {
                errorMessage = error.localizedDescription
                showError = true
            }
            isPurchasing = false
        }
    }

    // MARK: - Promo Code Section (무료 사용 코드)

    @ViewBuilder
    private func promoCodeSection() -> some View {
        VStack(spacing: DS.Spacing.sm) {
            if !showPromoField {
                Button(action: {
                    withAnimation { showPromoField = true }
                }) {
                    Text(L.Subscription.promoTitle.localized)
                        .font(DS.Font.subhead())
                        .foregroundColor(DS.Colors.textSecondary)
                        .underline()
                }
            } else {
                VStack(spacing: DS.Spacing.sm) {
                    HStack(spacing: DS.Spacing.xs) {
                        TextField(L.Subscription.promoPlaceholder.localized, text: $promoInput)
                            .textFieldStyle(.plain)
                            .font(DS.Font.body())
                            .foregroundColor(DS.Colors.textPrimary)
                            .autocorrectionDisabled()
                            #if os(iOS)
                            .textInputAutocapitalization(.characters)
                            #endif
                            .padding(.horizontal, DS.Spacing.sm)
                            .padding(.vertical, DS.Spacing.xs)
                            .background(
                                RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                                    .fill(DS.Colors.surface)
                            )
                            .onSubmit { redeemPromo() }

                        Button(action: { redeemPromo() }) {
                            Text(L.Subscription.promoApply.localized)
                                .font(DS.Font.subhead().weight(.semibold))
                                .foregroundColor(DS.Colors.onAccent)
                                .padding(.horizontal, DS.Spacing.md)
                                .padding(.vertical, DS.Spacing.xs)
                                .background(
                                    RoundedRectangle(cornerRadius: DS.Radius.sm, style: .continuous)
                                        .fill(DS.Colors.accentFillBottom)
                                )
                        }
                        .disabled(promoInput.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    if let result = promoResult {
                        switch result {
                        case .success(let expiry):
                            Text(String(format: L.Subscription.promoSuccess.localized,
                                        expiry.formatted(date: .abbreviated, time: .omitted)))
                                .font(DS.Font.caption())
                                .foregroundColor(DS.Colors.success)
                                .multilineTextAlignment(.center)
                        case .invalid:
                            Text(L.Subscription.promoInvalid.localized)
                                .font(DS.Font.caption())
                                .foregroundColor(.red)
                        }
                    }
                }
            }
        }
    }

    private func redeemPromo() {
        if subscriptionManager.redeemPromoCode(promoInput) {
            Haptics.soft()
            promoResult = .success(expiry: subscriptionManager.promoExpiryDate ?? Date())
            // 성공 메시지를 잠깐 보여준 뒤 페이월 닫기
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                dismiss()
            }
        } else {
            promoResult = .invalid
        }
    }

    // MARK: - Legal Section

    @ViewBuilder
    private func legalSection() -> some View {
        VStack(spacing: DS.Spacing.sm) {
            // 자동 갱신 안내 문구
            Text(L.Subscription.legalNotice.localized)
                .font(DS.Font.caption())
                .foregroundColor(DS.Colors.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            // 이용약관(EULA) / 개인정보 처리방침 링크
            HStack(spacing: DS.Spacing.md) {
                Button(action: { openURL(termsOfUseURL) }) {
                    Text(L.Subscription.termsOfUse.localized)
                        .font(DS.Font.caption().weight(.medium))
                        .foregroundColor(DS.Colors.textSecondary)
                        .underline()
                }

                Text("·")
                    .font(DS.Font.caption())
                    .foregroundColor(DS.Colors.textTertiary)

                Button(action: { openURL(privacyPolicyURL) }) {
                    Text(L.Subscription.privacyPolicy.localized)
                        .font(DS.Font.caption().weight(.medium))
                        .foregroundColor(DS.Colors.textSecondary)
                        .underline()
                }
            }
        }
        .padding(.top, DS.Spacing.xs)
    }
}
