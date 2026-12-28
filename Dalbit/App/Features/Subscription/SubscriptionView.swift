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

    /// 어디서 열었는가. 한도에서 왔으면 그 까닭과 돈을 내지 않고 계속 쓰는 길을 먼저 말한다.
    var entry: PaywallEntry = .settings

    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) var dismiss
    @Environment(\.openURL) var openURL
    @Environment(\.purchase) private var purchaseAction
    /// 고른 줄의 상품 ID — 처음엔 연 구독.
    @State private var pickedID = SubscriptionManager.yearlyProductId
    @State private var isPurchasing = false
    /// 무료 체험을 이미 쓴 사람에게는 체험 문구를 보이지 않는다.
    @State private var trialEligible = true
    @State private var showError = false
    @State private var errorMessage = ""

    // App Store 오퍼 코드(구독 할인·무료 기간 코드) — 애플 시트로 받는다.
    @State private var showOfferCodeSheet = false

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
                        // App Store 의 코드 사용 시트를 열 뿐이다: 애플이 검증하고 결제가 따라온다.
                        // ⚠️ 앱이 직접 코드를 받아 프리미엄을 여는 칸('무료 사용 코드')은 지침 3.1.1 로 거절돼
                        //    없앴다(2026-12-09) — 다시 만들지 말 것.
                        Button(action: { showOfferCodeSheet = true }) {
                            Label(L.Subscription.offerCode.localized, systemImage: "giftcard")
                                .font(DS.Font.subhead())
                                .foregroundColor(DS.Colors.textSecondary)
                        }
                        .accessibilityIdentifier("subscription.offerCode")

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
            // 같은 화면이 어느 문턱에서 열렸는지. 이미 Pro 인 사람이 다시 연 것은 사려는 것이 아니다.
            if !subscriptionManager.isPremium {
                UsageReportingService.record(event: entry.eventName, countsAsEngagement: false)
            }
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

            if entry == .soundLimit, !subscriptionManager.isPremium {
                limitNotice()
            }
        }
        .padding(.top, DS.Spacing.md)
    }

    /// 한도에 닿아 온 사람에게: 왜 열렸는지와, 돈을 내지 않고 계속 쓰는 길.
    /// 소리를 지우면 직접 만든 소리 수가 줄어 다시 만들 수 있다 (→ SubscriptionManager.canCreateMoreSounds).
    @ViewBuilder
    private func limitNotice() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            Text(String(format: L.Subscription.limitReached.localized, SubscriptionManager.freeMaxCustomSounds))
                .font(.body.weight(.semibold))
                .foregroundColor(DS.Colors.textPrimary)
            Text(L.Subscription.limitFreeWay.localized)
                .font(.body)
                .foregroundColor(DS.Colors.textSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .fill(DS.Colors.accentSoft)
        )
        .padding(.horizontal, DS.Spacing.md)
    }

    // MARK: - Feature Comparison

    @ViewBuilder
    private func featureComparison() -> some View {
        tierCard(
            title: L.Subscription.premiumTier.localized,
            icon: "crown.fill",
            color: DS.Colors.accent,
            features: [
                (L.Subscription.unlimitedSounds.localized, true)
            ],
            highlighted: true
        )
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
                                  detail: trialEligible ? subscriptionManager.trialText(for: monthly) : nil,
                                  price: L.Subscription.priceFormat.localized.replacingOccurrences(of: "{price}", with: monthly.displayPrice),
                                  selected: pickedProduct?.id == monthly.id) { pickedID = monthly.id }
                    if let yearly = subscriptionManager.yearlyProduct {
                        LeeoOptionRow(title: LeeoLadderText.yearly,
                                      detail: trialEligible ? subscriptionManager.trialText(for: yearly) : nil,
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
        .task(id: subscriptionManager.yearlyProduct?.id) {
            if let sub = (subscriptionManager.yearlyProduct ?? subscriptionManager.monthlyProduct)?.subscription {
                trialEligible = await sub.isEligibleForIntroOffer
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

// MARK: - 회원 카드 화면에 넘길 지금 요금제 (→ LeeoPlanLink)

extension SubscriptionManager {
    /// 무료면 nil.
    var plan: LeeoPlan? {
        guard isPremium else { return nil }
        return LeeoPlan(id: "premium", name: L.Subscription.premiumTier.localized, features: [
            .init(icon: "infinity", title: L.Subscription.unlimitedSounds.localized),
        ])
    }
}
