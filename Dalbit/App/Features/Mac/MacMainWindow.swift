//
//  MacMainWindow.swift
//  Dalbit
//
//  맥의 큰 창. 왼쪽에 소리 목록, 오른쪽에 지금 소리. 새 소리는 아이폰과 같은 만들기 화면(SoundStudioView)으로 만든다.
//  평소엔 메뉴 막대로 충분하다 — 이 창은 소리를 새로 만들거나 정리할 때 연다.
//

#if os(macOS)
import SwiftUI
import LeeoKit

struct MacMainWindow: View {
    static let id = "main"

    @EnvironmentObject private var viewModel: CustomSoundViewModel
    @EnvironmentObject private var subscriptionManager: SubscriptionManager
    @ObservedObject private var audio = AudioEngineManager.shared

    private enum Sheet: String, Identifiable {
        case studio, subscription, soundLimit, roadmap, feedback
        var id: String { rawValue }
    }
    @State private var sheet: Sheet?
    /// 만들기 화면에 펼쳐 놓을 소리. 새로 만들 때는 nil.
    @State private var studioSource: CustomSound?

    var body: some View {
        NavigationSplitView {
            List(selection: selectionBinding) {
                ForEach(viewModel.macSections, id: \.title) { section in
                    Section(section.title) {
                        ForEach(section.sounds) { sound in
                            Label(sound.title, systemImage: sound.macSymbol)
                                .tag(sound.id)
                                .contextMenu { rowMenu(sound) }
                        }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 260)
            .safeAreaInset(edge: .bottom) {
                Button(action: createTapped) {
                    Label(L.Listen.newSoundCreate.localized, systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .padding(12)
            }
        } detail: {
            nowPlaying
        }
        .toolbar {
            ToolbarItem {
                Menu {
                    Button(L.Subscription.title.localized) { sheet = .subscription }
                    Button(L.Roadmap.entry.localized) { sheet = .roadmap }
                    Button(L.Feedback.entry.localized) { sheet = .feedback }
                } label: {
                    Label(L.Settings.title.localized, systemImage: "ellipsis.circle")
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            NavigationStack { content(for: sheet) }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(L.Common.close.localized) { self.sheet = nil }
                    }
                }
                .frame(minWidth: 560, minHeight: 640)
        }
        #if DEBUG
        .onAppear { if MacShotScene.scene == "studio" { sheet = .studio } }
        #endif
    }

    /// 목록에서 고르면 바로 그 소리를 튼다 — 메뉴 막대와 같은 동작.
    private var selectionBinding: Binding<UUID?> {
        Binding(
            get: { viewModel.selectedSound?.id },
            set: { id in
                guard let id, let sound = viewModel.customSounds.first(where: { $0.id == id }) else { return }
                if viewModel.selectedSound?.id != id || !viewModel.isPlaying { viewModel.toggle(sound) }
            }
        )
    }

    // MARK: 지금 소리

    @ViewBuilder
    private var nowPlaying: some View {
        if let sound = viewModel.currentMacSound {
            VStack(spacing: 28) {
                Spacer()
                SoundPhoto(category: sound.category)
                    .overlay {
                        if sound.category.photoName == nil {
                            Image(systemName: sound.macSymbol)
                                .font(.system(size: 64, weight: .light))
                                .foregroundStyle(DS.Colors.accent)
                        }
                    }
                    .frame(width: 200, height: 200)
                    .clipShape(Circle())
                    .scaleEffect(viewModel.isPlaying ? 1 : 0.92)
                    .animation(.easeInOut(duration: 0.6), value: viewModel.isPlaying)
                    .accessibilityHidden(true)

                Text(sound.title)
                    .font(.largeTitle.weight(.semibold))
                    .multilineTextAlignment(.center)

                Button {
                    viewModel.togglePlayback()
                } label: {
                    Image(systemName: viewModel.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(DS.Colors.accent)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.space, modifiers: [])
                .accessibilityLabel(viewModel.isPlaying ? L.A11y.pause.localized : L.A11y.play.localized)

                MacVolumeSlider(volume: $audio.masterVolume)
                    .frame(maxWidth: 320)
                Spacer()
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ContentUnavailableView(L.Mac.pickSound.localized, systemImage: "moon.stars")
        }
    }

    // MARK: 목록 줄 메뉴

    @ViewBuilder
    private func rowMenu(_ sound: CustomSound) -> some View {
        Button(sound.isFavorite ? L.A11y.favoriteOn.localized : L.A11y.favorite.localized) {
            viewModel.toggleFavorite(sound)
        }
        Button(L.Common.edit.localized) { editTapped(sound) }
        if !sound.isPreset {
            Divider()
            Button(L.Common.delete.localized, role: .destructive) {
                if viewModel.selectedSound?.id == sound.id {
                    viewModel.stopSound()
                    viewModel.selectedSound = nil
                }
                if let index = viewModel.customSounds.firstIndex(where: { $0.id == sound.id }) {
                    viewModel.remove(at: index)
                }
            }
        }
    }

    // MARK: 시트

    /// 새 소리 만들기 — 아이폰과 같은 무료 한도를 따른다.
    private func createTapped() {
        let userCount = viewModel.customSounds.filter { !$0.isPreset }.count
        studioSource = nil
        sheet = subscriptionManager.canCreateMoreSounds(currentCount: userCount) ? .studio : .soundLimit
    }

    /// 내가 만든 소리는 그 소리를 고치고, 기본 소리는 그것에서 출발해 새 소리로 저장한다(무료 한도를 따른다).
    private func editTapped(_ sound: CustomSound) {
        let userCount = viewModel.customSounds.filter { !$0.isPreset }.count
        if sound.isPreset && !subscriptionManager.canCreateMoreSounds(currentCount: userCount) {
            sheet = .soundLimit
            return
        }
        studioSource = sound
        sheet = .studio
    }

    @ViewBuilder
    private func content(for sheet: Sheet) -> some View {
        switch sheet {
        case .studio:
            SoundStudioView(source: studioSource)
                .environmentObject(viewModel)
                .onDisappear { viewModel.loadSound() }
        case .subscription:
            SubscriptionView(entry: .menu)
                .environmentObject(subscriptionManager)
        case .soundLimit:
            // 무료 한도에 닿아 열린 구독 화면. 까닭과 무료로 계속 쓰는 길을 먼저 말한다.
            SubscriptionView(entry: .soundLimit)
                .environmentObject(subscriptionManager)
        case .roadmap:
            RoadmapScreen()
        case .feedback:
            FeedbackView()
        }
    }
}
#endif
