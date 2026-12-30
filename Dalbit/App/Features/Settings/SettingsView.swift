//
//  SettingsView.swift
//  Dalbit
//
//  설정 화면 — 사운드 옵션(효과음 끄기·즐겨찾기만 재생), 피드백 보내기, 앱 정보.
//  앱 버전을 7번 탭하면 개발자 히든 모드(접수된 피드백 인박스)가 열린다.
//  (구 타이머 설정 화면을 대체 — 타이머는 홈 위로 스와이프 화면에 있다)
//

import SwiftUI
import TipKit
import LeeoKit

struct SettingsView: View {

    /// 새 짜임에서 이 화면이 그리는 쪽. 지금 화면(스위치 꺼짐)은 늘 `.main` 하나다.
    enum Page { case main, supportInfo }
    var page: Page = .main
    /// 설정 ▸ 앞으로 만들 기능 ▸ 새 디자인. 켜면 칸 셋 + "지원과 정보" 한 줄로 선다.
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false
    @State private var showSupportInfo = false

    @EnvironmentObject var viewModel: CustomSoundViewModel
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    /// 큰 글씨(손쉬운 사용 크기)에서는 행의 글과 스위치를 위아래로 쌓는다.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ObservedObject private var audioManager = AudioEngineManager.shared
    // 즐겨찾기만 재생 모드 (홈의 곡 순환과 공유)
    @AppStorage("favoritesOnlyPlayback") private var favoritesOnlyPlayback = false

    @State private var showFeedback = false
    @State private var showAbout = false
    @State private var showRecap = false
    @State private var showRoadmap = false
    @State private var showWhatsNew = false
    /// 요금제(페이월) 화면 · 구매 복원 중 표시
    @State private var showSubscription = false
    @State private var isRestoring = false
    /// 메일 앱이 없어 mailto 를 못 열었을 때 — 주소를 복사해 두었다고 알린다.
    @State private var showMailCopied = false
    /// 다시 보기용 — 설정에서 끄면 다음 진입 때 안내가 되살아난다.
    @AppStorage("didShowOnboarding") private var didShowOnboarding = false
    @AppStorage("didShowGestureCoach") private var didShowGestureCoach = false
    @State private var showInbox = false
    @State private var showUsageStats = false
    @State private var showStability = false
    @State private var showSolarSystem = false
    @State private var showGalaxyMap = false
    // 자동 화면 어둡게 (앱 전체에 적용 — MainTabView의 .idleDimming()이 읽는다)
    @AppStorage("idleDimmingEnabled") private var idleDimmingEnabled = true
    // 홈의 달을 3D로 그릴지 (되돌릴 길)
    @AppStorage("use3DMoon") private var use3DMoon = true
    // 히든 모드: 앱 버전을 7번 탭하면 개발자 도구(피드백 인박스·사용 통계)가 드러난다
    @State private var developerMode = false
    @State private var versionTapCount = 0
    @State private var versionTapResetWork: DispatchWorkItem?

    /// 친구에게 보낼 링크 — 지금 고른(없으면 마지막에 들은) 소리.
    private var inviteURL: URL {
        viewModel.invite(for: viewModel.selectedSound ?? viewModel.lastSound).url
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "-"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "-"
        return "\(version) (\(build))"
    }

    var body: some View {
        ZStack {
            // 홈(메인)과 동일한 별이 움직이는 우주 배경
            StarryBackground()

            if newDesign {
                Group {
                    if page == .main { compactMainList() } else { supportInfoList() }
                }
                .listStyle(.grouped)
                .scrollContentBackground(.hidden)
                .tint(DS.Colors.accent)
                .dsConstrainedWidth()
            } else {
            ScrollView {
                VStack(alignment: .leading, spacing: DS.Spacing.xl) {
                    // 설정 화면에서 프리미엄 묶음은 언제나 맨 위다.
                    proSection()
                    soundSection()
                    displaySection()
                    supportSection()
                    aboutSection()
                    if developerMode { developerSection() }
                }
                .padding(.horizontal, DS.Spacing.screen)
                .padding(.top, DS.Spacing.md)
            }
            .dsConstrainedWidth()
            }
        }
        .navigationTitle(newDesign && page == .supportInfo
                         ? L.Settings.supportInfo.localized : L.Settings.title.localized)
        .navigationDestination(isPresented: $showSupportInfo) {
            SettingsView(page: .supportInfo)
        }
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $showSubscription) {
            SubscriptionView()
                .environmentObject(subscriptionManager)
        }
        .navigationDestination(isPresented: $showFeedback) {
            FeedbackView()
        }
        .navigationDestination(isPresented: $showAbout) {
            AboutDalbitView(
                // 안내를 되살리고 설정을 닫는다 — 홈으로 돌아가야 안내가 보이기 때문이다.
                onReplayOnboarding: {
                    didShowOnboarding = false
                    dismiss()
                },
                onReplayGestures: { didShowGestureCoach = false }
            )
        }
        .navigationDestination(isPresented: $showRecap) {
            ListeningRecapView()
        }
        .navigationDestination(isPresented: $showRoadmap) {
            RoadmapScreen()
        }
        .navigationDestination(isPresented: $showWhatsNew) {
            WhatsNewView { showWhatsNew = false }
                .navigationBarBackButtonHidden(false)
        }
        .alert(L.Support.mailCopiedTitle.localized, isPresented: $showMailCopied) {
            Button("OK") {}
        } message: {
            Text(String(format: L.Support.mailCopiedMessage.localized, DalbitSpec.developerEmail))
        }
        .navigationDestination(isPresented: $showInbox) {
            FeedbackInboxView()
        }
        .navigationDestination(isPresented: $showUsageStats) {
            UsageStatsView()
        }
        .navigationDestination(isPresented: $showSolarSystem) {
            PlanetPrototypeView()
        }
        .navigationDestination(isPresented: $showGalaxyMap) {
            GalaxyMapView()
        }
        .navigationDestination(isPresented: $showStability) {
            CrashReportsView()
        }
    }

    // MARK: - 새 짜임: 칸 셋 (프리미엄 / 켜고 끄는 것 / 들어가는 줄)

    @ViewBuilder
    private func compactMainList() -> some View {
        List {
            // 설정 화면에서 프리미엄 묶음은 언제나 맨 위다.
            Section {
                // 산 사람은 이 자리에서 내 회원 카드로, 무료면 요금제 화면으로 간다.
                if let plan = subscriptionManager.plan {
                    LeeoMemberCardRow<DalbitSpec>(plan) { SubscriptionView().environmentObject(subscriptionManager) }
                        .leeoStyle(.dalbit)
                        .foregroundColor(DS.Colors.textPrimary)
                        .dsDepth()
                        .listRowBackground(Color.clear)
                } else {
                    linkRow(L.Subscription.upgradeBadge.localized, identifier: "settings.plan") { showSubscription = true }
                }
                if let tipJar = subscriptionManager.tipJar {
                    TipJarListRow(tipJar: tipJar)
                }
                if let first = subscriptionManager.gifts.first, let last = subscriptionManager.gifts.last {
                    GiftLink(first: first, last: last, gifts: subscriptionManager.gifts)
                        .leeoStyle(.dalbit)
                        .foregroundColor(DS.Colors.textPrimary)
                        .dsDepth()
                .listRowBackground(Color.clear)
                }
                Button {
                    isRestoring = true
                    Task {
                        await subscriptionManager.restorePurchases()
                        isRestoring = false
                    }
                } label: {
                    HStack {
                        Text(L.Subscription.restore.localized).foregroundColor(DS.Colors.textPrimary)
                        Spacer()
                        LeeoPhaseIcon(isRestoring ? .loading : .idle)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isRestoring)
                .dsDepth()
                .listRowBackground(Color.clear)
            } header: {
                Text(LeeoTipText.planSection)
            }

            Section {
                let hasFavorites = !viewModel.customSounds.filter(\.isFavorite).isEmpty
                toggleRow(L.Library.effectsToggle.localized,
                          hint: L.Library.effectsToggleHint.localized,
                          isOn: Binding(
                            get: { audioManager.effectsMuted },
                            set: { newValue in
                                audioManager.effectsMuted = newValue
                                if newValue { EffectsOffTip().invalidate(reason: .actionPerformed) }
                            }))
                toggleRow(L.Library.favoritesOnly.localized,
                          hint: hasFavorites ? L.Library.favoritesOnlyHint.localized
                                             : L.Library.favoritesOnlyEmpty.localized,
                          isOn: $favoritesOnlyPlayback)
                    .disabled(!hasFavorites)
                toggleRow(L.Settings.idleDim.localized,
                          hint: L.Settings.idleDimHint.localized,
                          isOn: $idleDimmingEnabled)
                // 정한 잠잘 시간에 마지막 소리를 권하는 알림 — 무료 (→ ComebackReminder.swift)
                ComebackReminderRows(title: LocalizedStringKey(L.Reminder.toggle))
                    .foregroundColor(DS.Colors.textPrimary)
                    .dsDepth()
                .listRowBackground(Color.clear)
            }

            Section {
                linkRow(L.Recap.entry.localized) { showRecap = true }
                // 친구에게 권하기 — 지금 듣는 소리를 앱 없이 열리는 링크로 보낸다 (→ ClipInvite.swift).
                ShareLink(item: inviteURL, message: Text(L.Invite.message.localized)) {
                    Label(L.Invite.share.localized, systemImage: "square.and.arrow.up")
                        .foregroundColor(DS.Colors.textPrimary)
                }
                .dsDepth()
                .listRowBackground(Color.clear)
                linkRow(L.Roadmap.entry.localized) { showRoadmap = true }
                linkRow(L.Settings.supportInfo.localized, identifier: "settings.supportInfo") { showSupportInfo = true }
            }
        }
    }

    /// "지원과 정보" — 달빛 이야기 · 의견 · 업데이트 소식 · 메일 · 리뷰 · 백업 · 버전이 여기 모인다.
    @ViewBuilder
    private func supportInfoList() -> some View {
        List {
            Section {
                linkRow(L.About.entry.localized) { showAbout = true }
                linkRow(L.WhatsNew.entry.localized) { showWhatsNew = true }
            }

            Section {
                linkRow(L.Feedback.entry.localized) { showFeedback = true }
                linkRow(L.Support.mail.localized, identifier: "settings.mail", action: writeMail)
                linkRow(L.Support.review.localized, identifier: "settings.review", action: writeReview)
            }

            Section {
                // 같은 사람이 만든 다른 앱
                LeeoFamilySettingsRow<DalbitSpec>()
                    .leeoStyle(.dalbit)
                    .foregroundColor(DS.Colors.textPrimary)
                    .dsDepth()
                .listRowBackground(Color.clear)
                LeeoShareAppLink<DalbitSpec>()
                    .foregroundColor(DS.Colors.textPrimary)
                    .dsDepth()
                .listRowBackground(Color.clear)
                // 백업 및 복원 (LeeoKit 금고)
                NavigationLink { LeeoVaultView(appName: DalbitSpec.displayName) } label: {
                    Text(LeeoVaultText.entry).foregroundColor(DS.Colors.textPrimary)
                }
                .dsDepth()
                .listRowBackground(Color.clear)
                // Siri와 단축어 (LeeoKit)
                NavigationLink { LeeoShortcutsView(appName: DalbitSpec.displayName) } label: {
                    Text(LeeoShortcutsText.entry).foregroundColor(DS.Colors.textPrimary)
                }
                .dsDepth()
                .listRowBackground(Color.clear)
                // 내 데이터는 어디에 (LeeoKit)
                NavigationLink { LeeoDataPromiseView<DalbitSpec>() } label: {
                    Text(LeeoDataPromiseText.entry).foregroundColor(DS.Colors.textPrimary)
                }
                .dsDepth()
                .listRowBackground(Color.clear)
                // 앱 버전 — 7번 연속 누르면 개발자 도구가 아래에 드러난다
                Button(action: versionTapped) {
                    HStack {
                        Text(L.Settings.version.localized).foregroundColor(DS.Colors.textPrimary)
                        Spacer()
                        Text(appVersion).foregroundColor(DS.Colors.textSecondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .dsDepth()
                .listRowBackground(Color.clear)
                .accessibilityLabel("\(L.Settings.version.localized) \(appVersion)")
            }

            if developerMode {
                Section {
                    developerSection()
                        .dsDepth()
                .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
    }

    /// 다른 화면으로 들어가는 한 줄. 아이콘 · 설명 글 없이 이름과 화살표만.
    @ViewBuilder
    private func linkRow(_ title: String, identifier: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundColor(DS.Colors.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dsDepth()
                .listRowBackground(Color.clear)
        .accessibilityIdentifier(identifier ?? "")
    }

    /// 켜고 끄는 한 줄. 무엇이 달라지는지는 이름 아래 작은 글로 남긴다.
    @ViewBuilder
    private func toggleRow(_ title: String, hint: String, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundColor(DS.Colors.textPrimary)
                Text(hint)
                    .font(DS.Font.body())
                    .foregroundColor(DS.Colors.textSecondary)
            }
        }
        .dsDepth()
                .listRowBackground(Color.clear)
    }

    // MARK: - Pro Section (지금 등급 · 요금제 보기 · 응원 · 선물 · 구매 복원)

    @ViewBuilder
    private func proSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            sectionTitle(LeeoTipText.planSection)

            VStack(spacing: 0) {
                // 산 사람은 이 자리에서 내 회원 카드로, 무료면 요금제 화면으로 간다.
                // 프리미엄이어도 카드 아래 '요금제 보기' 로 갈 수 있다(연·평생으로 옮기기, 코드 입력).
                if subscriptionManager.plan != nil {
                    MemberCardPanelRow(subscriptionManager: subscriptionManager) { grade in
                        settingRow(icon: "creditcard.fill",
                                   iconColor: grade.tint,
                                   title: LeeoMemberCardText.entry,
                                   subtitle: grade.title) {
                            chevron()
                        }
                    }
                } else {
                    Button { showSubscription = true } label: {
                        settingRow(icon: "crown.fill",
                                   iconColor: DS.Colors.warm,
                                   title: L.Subscription.upgradeBadge.localized,
                                   subtitle: nil) {
                            chevron()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("settings.plan")
                }

                // 개발자 응원하기(팁) · 선물하기: 상품이 와야 서고, 설 때만 앞에 구분선을 단다.
                if let tipJar = subscriptionManager.tipJar {
                    TipJarPanelRow(tipJar: tipJar) { jar in
                        settingRow(icon: "heart.fill",
                                   iconColor: DS.Colors.warm,
                                   title: LeeoTipText.entry,
                                   subtitle: jar.level == nil ? LeeoTipText.entrySubtitle : nil) {
                            // 낸 사람에게는 설명 대신 후원자 배지.
                            if jar.level != nil { LeeoSupporterBadge(tipJar: jar) }
                            chevron()
                        }
                    }
                }
                if let first = subscriptionManager.gifts.first, let last = subscriptionManager.gifts.last {
                    GiftLink(first: first, last: last, gifts: subscriptionManager.gifts, inPanel: true)
                        .leeoStyle(.dalbit)
                        .foregroundColor(DS.Colors.textPrimary)
                }

                divider()

                Button {
                    isRestoring = true
                    Task {
                        await subscriptionManager.restorePurchases()
                        isRestoring = false
                    }
                } label: {
                    settingRow(icon: "arrow.clockwise",
                               iconColor: DS.Colors.accent,
                               title: L.Subscription.restore.localized,
                               subtitle: nil) {
                        LeeoPhaseIcon(isRestoring ? .loading : .idle)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isRestoring)
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()
        }
    }

    // MARK: - Sound Section (효과음 끄기 · 즐겨찾기만 재생)

    @ViewBuilder
    private func soundSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            sectionTitle(L.Settings.sectionSound.localized)

            VStack(spacing: 0) {
                // 효과음(물방울·새 등 레이어 사운드) 끄기 — 배경음악만 듣고 싶을 때
                settingRow(icon: audioManager.effectsMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                           iconColor: audioManager.effectsMuted ? DS.Colors.textSecondary : DS.Colors.accent,
                           title: L.Library.effectsToggle.localized,
                           subtitle: L.Library.effectsToggleHint.localized) {
                    Toggle("", isOn: Binding(
                        get: { audioManager.effectsMuted },
                        set: { newValue in
                            audioManager.effectsMuted = newValue
                            // 직접 꺼봤으면 안내 팁은 더 이상 필요 없음
                            if newValue {
                                EffectsOffTip().invalidate(reason: .actionPerformed)
                            }
                        }
                    ))
                    .labelsHidden()
                    .tint(DS.Colors.accent)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L.Library.effectsToggle.localized)
                .accessibilityValue(audioManager.effectsMuted ? L.Common.on.localized : L.Common.off.localized)

                divider()

                // 즐겨찾기만 재생 — 달을 지그시 눌러 담아 둔 소리만 순환
                let hasFavorites = !viewModel.customSounds.filter(\.isFavorite).isEmpty
                settingRow(icon: favoritesOnlyPlayback && hasFavorites ? "heart.fill" : "heart",
                           iconColor: favoritesOnlyPlayback && hasFavorites ? DS.Colors.warm : DS.Colors.textSecondary,
                           title: L.Library.favoritesOnly.localized,
                           subtitle: hasFavorites
                               ? L.Library.favoritesOnlyHint.localized
                               : L.Library.favoritesOnlyEmpty.localized) {
                    Toggle("", isOn: $favoritesOnlyPlayback)
                        .labelsHidden()
                        .tint(DS.Colors.warm)
                        .disabled(!hasFavorites)
                }
                .opacity(hasFavorites ? 1 : 0.55)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L.Library.favoritesOnly.localized)
                .accessibilityValue(favoritesOnlyPlayback ? L.Common.on.localized : L.Common.off.localized)
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()
        }
    }

    // MARK: - Support Section (피드백)

    @ViewBuilder
    private func displaySection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            sectionTitle(L.Settings.sectionDisplay.localized)

            VStack(spacing: 0) {
                // 잠시 안 쓰면 화면이 서서히 어두워짐 — 자는 동안 눈부시지 않게
                settingRow(icon: idleDimmingEnabled ? "moon.zzz.fill" : "sun.max",
                           iconColor: idleDimmingEnabled ? DS.Colors.accent : DS.Colors.textSecondary,
                           title: L.Settings.idleDim.localized,
                           subtitle: L.Settings.idleDimHint.localized) {
                    Toggle("", isOn: $idleDimmingEnabled)
                        .labelsHidden()
                        .tint(DS.Colors.accent)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L.Settings.idleDim.localized)
                .accessibilityValue(idleDimmingEnabled ? L.Common.on.localized : L.Common.off.localized)

                divider()

                // 정한 잠잘 시간에 마지막 소리를 권하는 알림 — 무료 (→ ComebackReminder.swift)
                ComebackReminderRows(inset: EdgeInsets(top: DS.Spacing.sm, leading: DS.Spacing.lg,
                                                       bottom: DS.Spacing.sm, trailing: DS.Spacing.lg)) { isOn in
                    settingRow(icon: isOn.wrappedValue ? "bell.fill" : "bell",
                               iconColor: isOn.wrappedValue ? DS.Colors.accent : DS.Colors.textSecondary,
                               title: L.Reminder.toggle.localized,
                               subtitle: L.Reminder.hint.localized) {
                        Toggle("", isOn: isOn)
                            .labelsHidden()
                            .tint(DS.Colors.accent)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(L.Reminder.toggle.localized)
                    .accessibilityValue(isOn.wrappedValue ? L.Common.on.localized : L.Common.off.localized)
                }
                .font(DS.Font.body())
                .foregroundColor(DS.Colors.textPrimary)
                .tint(DS.Colors.accent)
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()
        }
    }

    @ViewBuilder
    private func supportSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            sectionTitle(L.Settings.sectionSupport.localized)

            VStack(spacing: 0) {
                // 「이 앱이 뭘 하는 앱인지」가 먼저다 — 기록과 의견은 그걸 안 다음의 이야기다.
                Button { showAbout = true } label: {
                    settingRow(icon: "book",
                               iconColor: DS.Colors.accent,
                               title: L.About.entry.localized,
                               subtitle: L.About.entryHint.localized) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.About.entry.localized)

                divider()

                // 자기 기록을 본 직후가 의견을 남기기 가장 쉬운 순간이라 피드백 바로 위에 둔다.
                Button { showRecap = true } label: {
                    settingRow(icon: "moon.stars.fill",
                               iconColor: DS.Colors.accent,
                               title: L.Recap.entry.localized,
                               subtitle: nil) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.Recap.entry.localized)

                divider()

                // 친구에게 권하기 — 지금 듣는 소리를 앱 없이 열리는 링크로 보낸다 (→ ClipInvite.swift).
                ShareLink(item: inviteURL, message: Text(L.Invite.message.localized)) {
                    settingRow(icon: "square.and.arrow.up",
                               iconColor: DS.Colors.accent,
                               title: L.Invite.share.localized,
                               subtitle: L.Invite.entryHint.localized) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                divider()

                Button { showFeedback = true } label: {
                    settingRow(icon: "envelope",
                               iconColor: DS.Colors.accent,
                               title: L.Feedback.entry.localized,
                               subtitle: nil) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.Feedback.entry.localized)

                divider()

                // 앞으로 만들 기능 — 원본은 DalbitRoadmap.swift. 의견을 보내기 전에 이미 계획에 있는지 볼 수 있게 바로 아래에 둔다.
                Button { showRoadmap = true } label: {
                    settingRow(icon: "sparkles",
                               iconColor: DS.Colors.accent,
                               title: L.Roadmap.entry.localized,
                               subtitle: nil) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.Roadmap.entry.localized)

                divider()

                // 업데이트 소식 다시 보기 — 처음 열 때 한 번 뜬 안내를 놓친 사람을 위해.
                Button { showWhatsNew = true } label: {
                    settingRow(icon: "gift",
                               iconColor: DS.Colors.accent,
                               title: L.WhatsNew.entry.localized,
                               subtitle: String(format: L.WhatsNew.subtitle.localized, WhatsNewContent.version)) {
                        chevron()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.WhatsNew.entry.localized)

                divider()

                // 개발자에게 메일 — 의견 화면보다 길게, 사진을 붙여 쓰고 싶은 사람을 위해.
                Button(action: writeMail) {
                    settingRow(icon: "at",
                               iconColor: DS.Colors.accent,
                               title: L.Support.mail.localized,
                               subtitle: DalbitSpec.developerEmail) {
                        chevron()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.Support.mail.localized)
                .accessibilityIdentifier("settings.mail")

                divider()

                // App Store 리뷰 쓰기 — 작성 페이지로 바로 간다.
                Button(action: writeReview) {
                    settingRow(icon: "star.bubble",
                               iconColor: DS.Colors.warm,
                               title: L.Support.review.localized,
                               subtitle: L.Support.reviewHint.localized) {
                        chevron()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.Support.review.localized)
                .accessibilityIdentifier("settings.review")
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()

            // 같은 사람이 만든 다른 앱 · 친구에게 소개 — 판 안의 다른 줄과 같은 모양으로 둔다.
            VStack(spacing: 0) {
                let others = LeeoFamilyCatalog.others(for: DalbitSpec.self)
                if !others.isEmpty {
                    NavigationLink {
                        // 눌러 들어간 '함께 쓰는 앱' 화면도 이 앱의 밤하늘 색을 입는다.
                        LeeoFamilyView<DalbitSpec>().leeoStyle(.dalbit)
                    } label: {
                        settingRow(icon: "square.grid.2x2",
                                   iconColor: DS.Colors.accent,
                                   title: LeeoFamilyText.entry,
                                   subtitle: others.map(\.name).joined(separator: " · ")) {
                            chevron()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LeeoFamilyText.entry)

                    divider()
                }
                if let url = LeeoShareText.appStoreURL(appStoreID: DalbitSpec.appStoreID) {
                    ShareLink(item: url,
                              subject: Text(DalbitSpec.displayName),
                              message: Text(LeeoShareText.message(appName: DalbitSpec.displayName))) {
                        settingRow(icon: "square.and.arrow.up",
                                   iconColor: DS.Colors.accent,
                                   title: LeeoShareText.entry,
                                   subtitle: nil) {
                            chevron()
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(LeeoShareText.entry)
                }
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()
        }
    }

    @ViewBuilder
    private func chevron() -> some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(DS.Colors.textSecondary)
    }

    /// 메일 앱으로 개발자에게. 받는 쪽이 재현할 수 있게 앱·OS 버전을 본문 끝에 붙인다.
    /// 메일 앱이 없는 기기(지운 경우)에서는 주소를 복사해 두고 그렇게 알린다.
    private func writeMail() {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = DalbitSpec.developerEmail
        parts.queryItems = [
            URLQueryItem(name: "subject", value: String(format: L.Support.mailSubject.localized, appVersion)),
            URLQueryItem(name: "body", value: "\n\n\n\(L.App.name.localized) \(appVersion) · iOS \(UIDevice.current.systemVersion)")
        ]
        guard let url = parts.url else { return }
        openURL(url) { accepted in
            if !accepted {
                UIPasteboard.general.string = DalbitSpec.developerEmail
                showMailCopied = true
            }
        }
    }

    /// App Store 의 이 앱 리뷰 작성 페이지(`action=write-review`).
    private func writeReview() {
        guard let id = DalbitSpec.appStoreID,
              let url = URL(string: "https://apps.apple.com/app/id\(id)?action=write-review") else { return }
        LeeoReviewRequest.markRequested()
        openURL(url)
    }

    // MARK: - About Section (앱 버전 · 히든 모드)

    @ViewBuilder
    private func aboutSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            sectionTitle(L.Settings.sectionAbout.localized)

            VStack(spacing: 0) {
                // 백업 및 복원 — 매일 · 업데이트 직전 자동 백업을 보고 되살린다 (LeeoKit 금고)
                NavigationLink { LeeoVaultView(appName: DalbitSpec.displayName) } label: {
                    settingRow(icon: "externaldrive.badge.timemachine",
                               iconColor: DS.Colors.accent,
                               title: LeeoVaultText.entry,
                               subtitle: nil) {
                        chevron()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LeeoVaultText.entry)

                divider()

                // Siri와 단축어 — 말로 틀고 · 끄고 · 타이머를 거는 문장을 보여 준다 (LeeoKit)
                NavigationLink { LeeoShortcutsView(appName: DalbitSpec.displayName) } label: {
                    settingRow(icon: "mic",
                               iconColor: DS.Colors.accent,
                               title: LeeoShortcutsText.entry,
                               subtitle: nil) {
                        chevron()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LeeoShortcutsText.entry)

                divider()

                // 내 데이터는 어디에 — 무엇이 어디에 있는지, 개발자에게 보내는 것을 끄는 스위치 (LeeoKit)
                NavigationLink { LeeoDataPromiseView<DalbitSpec>() } label: {
                    settingRow(icon: "lock.shield",
                               iconColor: DS.Colors.accent,
                               title: LeeoDataPromiseText.entry,
                               subtitle: nil) {
                        chevron()
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LeeoDataPromiseText.entry)

                divider()

                // 앱 버전 — 7번 연속 탭하면 개발자 인박스(접수된 피드백)가 열린다
                Button(action: versionTapped) {
                    settingRow(icon: "moon.stars",
                               iconColor: DS.Colors.textSecondary,
                               title: L.Settings.version.localized,
                               subtitle: nil) {
                        Text(appVersion)
                            .font(DS.Font.body())
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(L.Settings.version.localized) \(appVersion)")
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()
        }
    }

    /// 개발자 전용 — 버전을 7번 탭하면 드러난다.
    /// 머리말을 두지 않는다. 행마다 "(개발자)"가 붙어 있어 한 번 더 말할 필요가 없다.
    @ViewBuilder
    private func developerSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            VStack(spacing: 0) {
                Button { showUsageStats = true } label: {
                    settingRow(icon: "chart.bar.xaxis",
                               iconColor: DS.Colors.accent,
                               title: L.Stats.entry.localized,
                               subtitle: L.Stats.entryHint.localized) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                divider()

                Button { showStability = true } label: {
                    settingRow(icon: "exclamationmark.triangle",
                               iconColor: DS.Colors.accent,
                               title: L.Stability.entry.localized,
                               subtitle: L.Stability.entryHint.localized) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                divider()

                Button { showInbox = true } label: {
                    settingRow(icon: "tray.full",
                               iconColor: DS.Colors.accent,
                               title: L.Stats.inboxEntry.localized,
                               subtitle: nil) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                divider()

                settingRow(icon: "circle.circle",
                           iconColor: DS.Colors.accent,
                           title: "3D 달 (개발자)",
                           subtitle: "끄면 예전 2D 달로 돌아간다") {
                    Toggle("", isOn: $use3DMoon)
                        .labelsHidden()
                        .tint(DS.Colors.accent)
                }

                divider()

                Button { showSolarSystem = true } label: {
                    settingRow(icon: "globe.americas",
                               iconColor: DS.Colors.accent,
                               title: "태양계 프로토타입 (개발자)",
                               subtitle: "수·금·지·화·목·토·천·해를 배회한다") {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)

                divider()

                Button { showGalaxyMap = true } label: {
                    settingRow(icon: "map",
                               iconColor: DS.Colors.accent,
                               title: "은하 지도 (개발자)",
                               subtitle: "내 위치·항로와 은하계에서의 자리") {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .buttonStyle(.plain)
            }
            .dsGlassPanel(radius: DS.Radius.md)
            .dsDepth()
        }
    }

    /// 앱 버전 7번 탭 → 히든 개발자 모드. 2초 쉬면 카운트 리셋.
    private func versionTapped() {
        versionTapCount += 1
        versionTapResetWork?.cancel()
        if versionTapCount >= 7 {
            versionTapCount = 0
            Haptics.light()
            // 바로 인박스로 보내지 않고 도구 묶음을 드러낸다 — 통계와 인박스 둘 다 있어서다.
            withAnimation { developerMode = true }
        } else {
            let work = DispatchWorkItem { versionTapCount = 0 }
            versionTapResetWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0, execute: work)
        }
    }

    // MARK: - Row Building Blocks

    @ViewBuilder
    private func sectionTitle(_ text: String) -> some View {
        Text(text)
            .font(DS.Font.body().weight(.semibold))
            .foregroundColor(DS.Colors.textTertiary)
            .padding(.leading, DS.Spacing.xs)
    }

    @ViewBuilder
    private func settingRow<Trailing: View>(icon: String,
                                            iconColor: Color,
                                            title: String,
                                            subtitle: String?,
                                            @ViewBuilder trailing: () -> Trailing) -> some View {
        // 손쉬운 사용 크기의 글씨에서는 글이 스위치 옆에 서너 글자씩 끊겨 쌓인다 —
        // 그때는 글을 한 줄 전체로 쓰고 스위치·화살표는 그 아래로 내린다.
        let stacked = dynamicTypeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DS.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: DS.Spacing.sm))
        layout {
            HStack(spacing: DS.Spacing.sm) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(iconColor)
                    .frame(width: 22)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(DS.Font.body().weight(.semibold))
                        .foregroundColor(DS.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let subtitle {
                        Text(subtitle)
                            .font(DS.Font.body())
                            .foregroundColor(DS.Colors.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            if !stacked { Spacer() }

            trailing()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, DS.Spacing.lg)
        .padding(.vertical, DS.Spacing.sm)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func divider() -> some View {
        RowDivider()
    }
}

struct SettingsView_Previews: PreviewProvider {
    static var previews: some View {
        NavigationStack { SettingsView() }
            .environmentObject(CustomSoundViewModel())
            .environmentObject(SubscriptionManager())
            .preferredColorScheme(.dark)
    }
}

// MARK: - 응원하기 (팁)

/// 설정 판 안의 줄 사이 구분선.
private struct RowDivider: View {
    var body: some View {
        Rectangle()
            .fill(DS.Colors.separator)
            .frame(height: 1)
            .padding(.leading, DS.Spacing.lg + 22 + DS.Spacing.sm)
    }
}

/// 요금제 판 안의 '개발자 응원하기' 줄. 상품이 와야 서므로 `LeeoTipJar` 를 따로 관찰한다. 설 때만 앞에 구분선을 단다.
/// 줄 모양(`row`)은 설정 판의 다른 줄과 같게 부르는 쪽이 그린다.
private struct TipJarPanelRow<Row: View>: View {
    @ObservedObject var tipJar: LeeoTipJar
    @ViewBuilder let row: (LeeoTipJar) -> Row

    var body: some View {
        if tipJar.isAvailable {
            RowDivider()
            NavigationLink {
                LeeoTipJarView<DalbitSpec>(tipJar: tipJar).leeoStyle(.dalbit)
            } label: {
                row(tipJar)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LeeoTipText.entry)
            .task { await tipJar.syncSupporter(containerIdentifier: DalbitSpec.feedback.containerIdentifier) }
        }
    }
}

/// 요금제 판 안의 '내 회원 카드' 줄. 산 사람에게만 선다.
private struct MemberCardPanelRow<Row: View>: View {
    @ObservedObject var subscriptionManager: SubscriptionManager
    @ObservedObject private var membership = LeeoMembership.shared
    @ViewBuilder let row: (LeeoCardGrade) -> Row

    var body: some View {
        if let plan = subscriptionManager.plan,
           let grade = LeeoCardGrade.of(planID: plan.id, supporter: membership.supporter) {
            NavigationLink {
                LeeoMemberCardView<DalbitSpec>(plan) {
                    SubscriptionView().environmentObject(subscriptionManager)
                }
                .leeoStyle(.dalbit)
            } label: {
                row(grade)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(LeeoMemberCardText.entry)
        }
    }
}

/// 새 짜임 첫 칸(요금제와 응원) 안의 응원하기 줄. 상품이 와야 선다.
private struct TipJarListRow: View {
    @ObservedObject var tipJar: LeeoTipJar

    var body: some View {
        if tipJar.isAvailable {
            LeeoTipJarLink<DalbitSpec>(tipJar: tipJar)
                .leeoStyle(.dalbit)
                .foregroundColor(DS.Colors.textPrimary)
                .dsDepth()
                .listRowBackground(Color.clear)
        }
    }
}

/// 선물하기 줄. 들어가면 기간(1개월 · 1년)을 고르고 선물하는 한 화면이다(LeeoKit `LeeoGiftPickerView`).
/// ⚠️ 상품이 App Store 에서 와야 줄이 선다(`isAvailable`). 이미 보냈거나 결제만 되고 코드를 못 받은 선물이 있으면 늘 선다.
/// ⚠️ 선물 엔진은 따로 지켜본다 — 상품은 앱이 뜬 뒤에 온다. 적힌 순서대로 불러오므로 마지막이 오면 다 온 것이다.
/// ⚠️ 문구는 모두 LeeoKit 카탈로그(`LeeoGiftText`)에 있다.
private struct GiftLink: View {
    @ObservedObject var first: LeeoGiftStore
    @ObservedObject var last: LeeoGiftStore
    let gifts: [LeeoGiftStore]
    /// 지금 짜임의 요금제 판 안에 설 때: 앞에 구분선을 달고 판 안쪽 여백을 준다.
    var inPanel = false
    @State private var showSupport = false

    private var senders: [LeeoGiftStore] {
        gifts.filter { $0.isAvailable || $0.pendingCount > 0 || !$0.sentGifts.isEmpty }
    }

    var body: some View {
        let senders = self.senders
        if !senders.isEmpty {
            if inPanel { RowDivider() }
            NavigationLink {
                LeeoGiftPickerView<DalbitSpec>(gifts: senders, showsRedeemLink: false,
                                               onContactSupport: { showSupport = true })
                    .sheet(isPresented: $showSupport) {
                        NavigationStack {
                            LeeoFeedbackView<DalbitSpec>(initialType: .bug,
                                                         extraInfo: gifts.flatMap(\.supportLines),
                                                         initialCategory: .purchase)
                        }
                    }
            } label: {
                Label(LeeoGiftText.sendEntry, systemImage: "gift")
            }
            .padding(.horizontal, inPanel ? DS.Spacing.lg : 0)
            .padding(.vertical, inPanel ? DS.Spacing.sm : 0)
        }
    }
}

extension LeeoStyle {
    /// LeeoKit 화면이 입는 이 앱의 밤하늘 색.
    static var dalbit: LeeoStyle {
        LeeoStyle(accent: DS.Colors.accent,
                  bg: DS.Colors.background,
                  surface: DS.Colors.surface,
                  surfaceAlt: DS.Colors.surfaceElevated,
                  text: DS.Colors.textPrimary,
                  textMuted: DS.Colors.textSecondary,
                  textFaint: DS.Colors.textTertiary)
    }
}
