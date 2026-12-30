//
//  TrackLibraryView.swift
//  Dalbit
//
//  보관함의 새 짜임 — 음반 뒷면의 곡 목록. 번호와 곡 이름 한 줄, 지금 나오는 곡만 달빛 색이다.
//  설정 ▸ 앞으로 만들 기능 ▸ 새 디자인(`design.new`)을 켰을 때만 보인다. 끄면 `SavedSoundsListView` 가 선다.
//  모두에게 낼 때 `SavedSoundsListView` 를 지우고 이 화면만 남긴다.
//

import SwiftUI
import LeeoKit

struct TrackLibraryView: View {
    @EnvironmentObject var viewModel: CustomSoundViewModel
    @EnvironmentObject var subscriptionManager: SubscriptionManager
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var searchText = ""
    /// 즐겨찾기에 담을 때마다 하나씩 오른다 — 목록 위에서 별이 터진다(빼는 때는 오르지 않는다).
    @State private var favoriteBursts = 0
    @State private var showCreateView = false
    /// 구독 화면을 연 자리. nil 이면 닫혀 있다 (→ PaywallEntry).
    @State private var paywallEntry: PaywallEntry?
    @State private var editingSound: CustomSound? = nil
    @State private var showEditView = false
    @State private var showSettings = false
    /// 달 화면으로 접기.
    var onClose: () -> Void

    var body: some View {
        // 배경은 두지 않는다. 달 화면과 같은 밤하늘(상위의 별 배경)이 그대로 비친다.
        Group {
            if viewModel.customSounds.isEmpty {
                ContentUnavailableView(L.Listen.noSavedSounds.localized,
                                       systemImage: "music.note.list",
                                       description: Text(L.Listen.createFirstSound.localized))
            } else {
                trackList()
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) { topBar() }
        .sheet(item: $paywallEntry) { entry in
            SubscriptionView(entry: entry)
                .environmentObject(subscriptionManager)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .navigationDestination(isPresented: $showCreateView) {
            SoundStudioView()
                .environmentObject(viewModel)
                .onDisappear { viewModel.loadSound() }
        }
        .navigationDestination(isPresented: $showEditView) {
            if let editing = editingSound {
                // 고치기도 만들기 화면이다 — 겹친 소리 · 배경 · 음량을 저장한 그대로 펼쳐 놓고 고친다.
                SoundStudioView(source: editing)
                    .environmentObject(viewModel)
                    .onDisappear { viewModel.loadSound() }
            }
        }
        .navigationDestination(isPresented: $showSettings) {
            SettingsView()
        }
        .onAppear {
            viewModel.loadSound()
            viewModel.loadPresetSounds()
        }
    }

    // MARK: - 위 줄 (접기 · 제목 · 설정 · ＋)

    /// 이 페이지는 달 화면의 세로 페이저 안에 있어서 시스템 내비게이션 막대를 쓸 수 없다
    /// (막대를 가진 스택을 안에 또 두면 막대가 달 화면 위에 남는다). 그래서 한 줄을 직접 둔다.
    @ViewBuilder
    private func topBar() -> some View {
        HStack(spacing: 0) {
            Button(action: onClose) {
                // 보관함은 아래로 굴려 내려온 페이지다. 돌아가려면 위로 굴린다.
                Image(systemName: "chevron.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(DS.Colors.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L.Common.close.localized)
            .accessibilityInputLabels([Text(L.Voice.close.localized), Text(L.Common.close.localized)])
            .accessibilityIdentifier("library.close")

            // 설정으로 가는 길은 아직 여기 하나뿐이라 톱니를 남긴다.
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 17))
                    .foregroundColor(DS.Colors.textSecondary)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L.Settings.title.localized)
            .accessibilityInputLabels([Text(L.Voice.settings.localized)])
            .accessibilityIdentifier("library.settings")

            Spacer(minLength: 0)

            Button(action: createTapped) {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(DS.Colors.accent)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(L.A11y.createNewButton.localized)
            .accessibilityInputLabels([Text(L.Voice.newSound.localized), Text(L.A11y.createNewButton.localized)])
            .accessibilityIdentifier("library.add")
        }
        .overlay {
            Text(L.Listen.savedSounds.localized)
                .font(DS.Font.headline())
                .foregroundColor(DS.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, 96)
                .accessibilityAddTraits(.isHeader)
        }
        .padding(.horizontal, DS.Spacing.xs)
        // 목록이 이 줄 뒤로 지나가도 글자가 겹쳐 보이지 않게.
        .background {
            if reduceTransparency { DS.Colors.background } else { Rectangle().fill(.ultraThinMaterial) }
        }
    }

    // MARK: - 곡 목록

    private func trackList() -> some View {
        ScrollViewReader { proxy in
            trackListBody()
                // 검색칸은 목록 맨 위 한 줄이고, 처음에는 그 아래부터 보인다. 목록을 당기면 나온다.
                .onAppear {
                    if let first = sections.first?.sounds.first { proxy.scrollTo(first.id, anchor: .top) }
                }
        }
    }

    /// 목록 맨 위의 검색 한 줄.
    @ViewBuilder
    private func searchRow() -> some View {
        HStack(spacing: DS.Spacing.xs) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(DS.Colors.textTertiary)
                .accessibilityHidden(true)
            TextField(L.Listen.soundSearch.localized, text: $searchText)
                .foregroundColor(DS.Colors.textPrimary)
                .tint(DS.Colors.accent)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(DS.Colors.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L.A11y.clearSearch.localized)
            }
        }
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DS.Colors.separator)
    }

    private func trackListBody() -> some View {
        List {
            searchRow()
            if searchText.isEmpty {
                ForEach(sections) { section in
                    Section {
                        ForEach(section.sounds) { trackRow($0) }
                    } header: {
                        Text(section.title)
                    }
                }
            } else if searchResults.isEmpty {
                ContentUnavailableView.search(text: searchText)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(searchResults) { trackRow($0) }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.immediately)
        .leeoBurst(trigger: favoriteBursts, symbol: "star.fill", color: DS.Colors.warm)
    }

    /// 즐겨찾기 토글 — 담는 쪽일 때만 별을 터뜨린다.
    private func toggleFavorite(_ sound: CustomSound) {
        if !sound.isFavorite { favoriteBursts += 1 }
        viewModel.toggleFavorite(sound)
    }

    /// 한 줄 = 번호 + 곡 이름. 즐겨찾기 · 편집 · 지우기는 밀어서 한다.
    @ViewBuilder
    private func trackRow(_ sound: CustomSound) -> some View {
        let isCurrent = viewModel.selectedSound?.id == sound.id
        let isSounding = isCurrent && viewModel.isPlaying
        Button { selectSound(sound) } label: {
            HStack(alignment: .firstTextBaseline, spacing: DS.Spacing.sm) {
                Group {
                    if isSounding {
                        Image(systemName: "play.fill")
                    } else {
                        Text(String(format: "%02d", trackNumbers[sound.id] ?? 0))
                            .monospacedDigit()
                    }
                }
                .font(DS.Font.body())
                .foregroundColor(isCurrent ? DS.Colors.accent : DS.Colors.textSecondary)
                .frame(minWidth: 26, alignment: .leading)

                Text(sound.title)
                    .font(DS.Font.body().weight(isCurrent ? .semibold : .regular))
                    .foregroundColor(isCurrent ? DS.Colors.accent : DS.Colors.textPrimary)
                    .lineLimit(2)
                    .allowsTightening(true)

                Spacer(minLength: 0)

                if sound.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.system(size: 11))
                        .foregroundColor(DS.Colors.textSecondary)
                }
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dsDepth()
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DS.Colors.separator)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel(sound))
        .accessibilityAddTraits(isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(L.A11y.playSoundHint.localized)
        .accessibilityActions {
            Button(L.A11y.favorite.localized) { toggleFavorite(sound) }
            Button(L.Common.edit.localized) { startEdit(sound) }
            if !sound.isPreset {
                Button(L.Common.delete.localized) { deleteSound(sound) }
            }
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            Button { toggleFavorite(sound) } label: {
                Label(L.A11y.favorite.localized, systemImage: sound.isFavorite ? "star.slash.fill" : "star.fill")
            }
            .tint(DS.Colors.accentFillBottom)
            ShareLink(item: viewModel.invite(for: sound).url, message: Text(L.Invite.message.localized)) {
                Label(L.Invite.share.localized, systemImage: "square.and.arrow.up")
            }
            .tint(DS.Colors.accent)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: !sound.isPreset) {
            if !sound.isPreset {
                Button(role: .destructive) { deleteSound(sound) } label: {
                    Label(L.Common.delete.localized, systemImage: "trash")
                }
            }
            // 기본 소리도 고칠 수 있다 — 고친 것은 내 소리로 저장된다.
            Button { startEdit(sound) } label: {
                Label(L.Common.edit.localized, systemImage: "slider.horizontal.3")
            }
            .tint(DS.Colors.accentFillBottom)
        }
    }

    // MARK: - 묶음과 번호

    /// 꺼내 쓸 것이 위에: 즐겨찾기 → 내가 만든 소리 → 최근 → 기본 소리(분류별).
    private var sections: [LibrarySection] { viewModel.librarySections }

    /// 음반처럼 묶음을 넘어 이어지는 번호. 검색 중에도 같은 번호를 쓴다.
    private var trackNumbers: [UUID: Int] {
        var numbers: [UUID: Int] = [:]
        for (offset, sound) in sections.flatMap(\.sounds).enumerated() {
            numbers[sound.id] = offset + 1
        }
        return numbers
    }

    private var searchResults: [CustomSound] {
        sections.flatMap(\.sounds).filter { $0.title.localizedCaseInsensitiveContains(searchText) }
    }

    // MARK: - Actions

    private func createTapped() {
        let userCount = viewModel.customSounds.filter { !$0.isPreset }.count
        if subscriptionManager.canCreateMoreSounds(currentCount: userCount) {
            showCreateView = true
        } else {
            paywallEntry = .soundLimit
        }
    }

    private func selectSound(_ sound: CustomSound) {
        viewModel.selectedSound = sound
        viewModel.play(with: sound)
        PlaySoundIntent.donate(sound)
    }

    /// 내가 만든 소리는 그 소리를 고치고, 기본 소리는 그것에서 출발해 새 소리로 저장한다
    /// (새 소리가 하나 느는 것이라 만들기와 같은 무료 한도를 따른다).
    private func startEdit(_ sound: CustomSound) {
        let userCount = viewModel.customSounds.filter { !$0.isPreset }.count
        if sound.isPreset && !subscriptionManager.canCreateMoreSounds(currentCount: userCount) {
            paywallEntry = .soundLimit
            return
        }
        if viewModel.isPlaying { viewModel.stopSound() }
        editingSound = sound
        showEditView = true
    }

    private func deleteSound(_ sound: CustomSound) {
        guard let index = viewModel.customSounds.firstIndex(where: { $0.id == sound.id }) else { return }
        viewModel.remove(at: index)
        AccessibilityNotification.Announcement(
            String(format: L.Announce.soundDeleted.localized, sound.title)
        ).post()
    }

    private func accessibilityLabel(_ sound: CustomSound) -> String {
        var parts = [sound.title, sound.category.displayName]
        if sound.isFavorite { parts.append(L.A11y.favoriteOn.localized) }
        return parts.joined(separator: ", ")
    }
}
