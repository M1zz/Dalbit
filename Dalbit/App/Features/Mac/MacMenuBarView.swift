//
//  MacMenuBarView.swift
//  Dalbit
//
//  맥의 주인공 — 메뉴 막대의 달. 일하면서 저장해 둔 소리를 골라 켜고 끄고, 음량을 맞춘다.
//  재생기 · 저장소는 아이폰과 같은 것(CustomSoundViewModel · AudioEngineManager)을 쓴다.
//

#if os(macOS)
import SwiftUI
import AppKit

struct MacMenuBarView: View {
    @EnvironmentObject private var viewModel: CustomSoundViewModel
    @ObservedObject private var audio = AudioEngineManager.shared
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            nowPlaying
            MacVolumeSlider(volume: $audio.masterVolume)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(viewModel.macSections, id: \.title) { section in
                        Text(section.title)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 6)
                            .padding(.horizontal, 6)
                        ForEach(section.sounds) { sound in
                            MacMenuRow(sound: sound,
                                       isCurrent: viewModel.selectedSound?.id == sound.id,
                                       isPlaying: viewModel.isPlaying) {
                                viewModel.toggle(sound)
                            }
                        }
                    }
                }
            }
            .frame(maxHeight: 340)
            Divider()
            HStack {
                Button(L.Mac.openWindow.localized) {
                    openWindow(id: MacMainWindow.id)
                    NSApp.activate()
                }
                Spacer()
                Button(L.Mac.quit.localized) { NSApp.terminate(nil) }
                    .keyboardShortcut("q")
            }
            .buttonStyle(.borderless)
        }
        .padding(12)
        .frame(width: 300)
    }

    /// 지금 소리와 켜기 · 끄기 단추.
    private var nowPlaying: some View {
        HStack(spacing: 10) {
            Button {
                viewModel.togglePlayback()
            } label: {
                Image(systemName: viewModel.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(DS.Colors.accent)
            }
            .buttonStyle(.plain)
            .disabled(viewModel.currentMacSound == nil)
            .accessibilityLabel(viewModel.isPlaying ? L.A11y.pause.localized : L.A11y.play.localized)

            Text(viewModel.currentMacSound?.title ?? L.Mac.pickSound.localized)
                .font(.headline)
                .lineLimit(1)
        }
    }
}

/// 메뉴 막대 목록의 한 줄. 누르면 그 소리를 켜고, 켜져 있던 소리면 끈다.
private struct MacMenuRow: View {
    let sound: CustomSound
    let isCurrent: Bool
    let isPlaying: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: sound.macSymbol)
                    .frame(width: 18)
                    .foregroundStyle(DS.Colors.accent)
                Text(sound.title).lineLimit(1)
                Spacer()
                if isCurrent && isPlaying {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(DS.Colors.accent)
                } else if sound.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 5)
            .padding(.horizontal, 6)
            .contentShape(Rectangle())
            .background(RoundedRectangle(cornerRadius: 6)
                .fill(hovering ? Color.primary.opacity(0.08) : .clear))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityValue(isCurrent && isPlaying ? L.A11y.play.localized : "")
    }
}

/// 달빛만의 음량. 시스템 음량은 그대로 두고 배경음만 줄이고 키운다.
struct MacVolumeSlider: View {
    @Binding var volume: Float

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
            Slider(value: $volume, in: 0...1)
                .accessibilityLabel(L.Customize.volume.localized)
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
        }
        .font(.caption)
    }
}

// MARK: - 맥 메뉴 막대 · 창이 같이 쓰는 재생 동작

extension CustomSoundViewModel {
    /// 목록 순서: 즐겨찾기 → 내가 만든 소리 → 기본 소리. 한 소리는 한 번만 나온다.
    var macSections: [(title: String, sounds: [CustomSound])] {
        let favorites = customSounds.filter(\.isFavorite)
        let mine = customSounds.filter { !$0.isPreset && !$0.isFavorite }
        let presets = customSounds.filter { $0.isPreset && !$0.isFavorite }
        return [(L.A11y.favorite.localized, favorites),
                (L.Listen.mySounds.localized, mine),
                (L.Mac.presets.localized, presets)]
            .filter { !$0.sounds.isEmpty }
    }

    /// 켜고 끌 소리 — 고른 것이 있으면 그것, 없으면 지난번에 듣던 것, 그것도 없으면 맨 위 소리.
    var currentMacSound: CustomSound? {
        selectedSound
            ?? customSounds.first { $0.id == lastSound.id }
            ?? macSections.first?.sounds.first
    }

    /// 지금 소리를 켜거나 끈다.
    func togglePlayback() {
        if isPlaying {
            stopSound()
        } else if let sound = currentMacSound {
            start(sound)
        }
    }

    /// 다른 소리를 누르면 바꿔 켜고, 켜져 있던 소리를 누르면 끈다.
    func toggle(_ sound: CustomSound) {
        if isPlaying && selectedSound?.id == sound.id {
            stopSound()
        } else {
            start(sound)
        }
    }

    private func start(_ sound: CustomSound) {
        setSelectedSound(sound)
        lastSound = sound
        play(with: sound)
    }
}

extension CustomSound {
    /// 목록 그림. 효과음이 없는 배경음 소리는 카테고리가 비어 있어 달 그림을 쓴다.
    var macSymbol: String { category == .none ? "moon.stars" : category.iconName }
}
#if DEBUG
/// 스토어 스크린샷 장면(`-macShot menu | main | studio`)을 앱을 켜자마자 연다. 출시 빌드에는 없다.
/// 메뉴 막대 앱은 켤 때 창이 없어서, 늘 그려지는 메뉴 막대 아이콘에 걸어 둔다 (→ DalbitApp).
struct MacShotScene: ViewModifier {
    static let panelID = "shot-panel"
    static var scene: String? { UserDefaults.standard.string(forKey: "macShot") }
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.task {
            switch Self.scene {
            case "menu": openWindow(id: Self.panelID)
            case "main", "studio": openWindow(id: MacMainWindow.id)
            default: return
            }
            NSApp.activate()
        }
    }
}
#endif
#endif
