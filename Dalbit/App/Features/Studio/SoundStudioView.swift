//
//  SoundStudioView.swift
//  Dalbit
//
//  소리 생성 과정 개편:
//  1) "어디서 들리나요?"에서 배경음(분위기)을 먼저 고르고
//  2) 배경음이 설정되면 그 위에 올릴 효과음들을 여러 개 골라 조합한다.
//
//  있는 소리를 고칠 때도 이 화면이다(`source`). 내가 만든 소리는 그 소리를 덮어쓰고,
//  기본 소리는 그것에서 출발해 새 소리로 저장한다.
//

import SwiftUI
import LeeoKit

// MARK: - Studio Layer (선택된 효과음 + 개인화 값)

/// 스튜디오에서 선택한 효과음 1개 (필터 + 카테고리 + 개인화 파라미터)
struct StudioLayer: Identifiable, Equatable {
    let filter: AudioFilter
    let category: SoundCategory
    var variation: AudioVariation
    var id: AudioFilter { filter }
}

// MARK: - Mood (한 번에 만들기)

/// 기분 하나로 시작한다 — 누르면 그 분위기의 배경과 소리 한두 개가 겹쳐져 바로 들린다.
/// 빈 화면에서 수십 개 중에 고르게 하지 않으려는 것이다. 다시 누르면 다른 조합이 나온다.
struct StudioMood: Identifiable {
    let id: String
    let titleKey: String
    let icon: String
    /// 깔리는 배경(여럿이면 하나를 고른다). 비어 있으면 배경 없이 소리만 겹친다.
    let backgrounds: [BackgroundSound]
    /// 늘 들어가는 소리와, 그 위에 하나를 골라 얹는 소리.
    let base: [AudioFilter]
    let extras: [AudioFilter]

    static let all: [StudioMood] = [
        .init(id: "rain", titleKey: L.Studio.moodRain, icon: "cloud.rain.fill",
              backgrounds: [.rain], base: [], extras: [.Owl, .Cave, .WaterDrop, .SingingBowl, .RainMaker]),
        .init(id: "forest", titleKey: L.Studio.moodForest, icon: "tree.fill",
              backgrounds: [], base: [.ForestBird, .SpringForest, .Jungle], extras: [.Owl, .Cuckoo, .Woodpecker, .WaterDrop]),
        .init(id: "sea", titleKey: L.Studio.moodSea, icon: "water.waves",
              backgrounds: [.wave], base: [], extras: [.Bird, .SingingBowl, .Underwater, .Atmosphere]),
        .init(id: "meditation", titleKey: L.Studio.moodMeditation, icon: "figure.mind.and.body",
              backgrounds: [.meditation], base: [], extras: [.TibetanBowl, .Bell, .BowlDeep, .SingingBowl]),
        .init(id: "space", titleKey: L.Studio.moodSpace, icon: "moon.stars.fill",
              backgrounds: [.space, .spaceDeep, .spaceDrift, .spaceOrbit], base: [], extras: [.Atmosphere, .Underwater, .Vibration, .MeditationPad]),
    ]

    /// 이번에 틀 조합. 숲처럼 바탕이 소리인 분위기는 바탕 하나 + 얹는 소리 하나, 나머지는 얹는 소리 하나나 둘.
    func roll() -> (background: BackgroundSound?, filters: [AudioFilter]) {
        var filters = base.randomElement().map { [$0] } ?? []
        filters += extras.shuffled().prefix(base.isEmpty ? Int.random(in: 1...2) : 1)
        return (backgrounds.randomElement(), filters)
    }
}

// MARK: - Quick Fix (귀에 거슬릴 때)

/// 거슬리는 점을 말로 고르면 고쳐 준다 — 무엇을 얼마나 돌려야 하는지 몰라도 된다.
/// 화면과 떨어뜨려 둔 것은 시험하기 위해서다. 모두 "한 번 누르면 조금"이고, 여러 번 누르면 더 간다.
enum StudioFix {
    /// 너무 규칙적일 때: 간격 · 음량 · 높낮이가 매번 조금씩 달라지게 한다.
    static func loosen(_ layers: [StudioLayer]) -> [StudioLayer] {
        layers.map { layer in
            var layer = layer
            layer.variation.intervalVariation = min(layer.variation.intervalVariation + 0.3, 0.9)
            layer.variation.volumeVariation = min(layer.variation.volumeVariation + 0.1, 0.3)
            layer.variation.pitchVariation = min(layer.variation.pitchVariation + 0.4, 1.2)
            return layer
        }
    }

    /// 하나만 너무 클 때: 가장 큰 것(배경 포함)을 4분의 1 줄인다.
    static func tame(_ layers: [StudioLayer], background: Float?) -> (layers: [StudioLayer], background: Float?) {
        let loudest = layers.map(\.variation.volume).max() ?? 0
        if let background, background >= loudest { return (layers, background * 0.75) }
        return (layers.map { layer in
            guard layer.variation.volume >= loudest else { return layer }
            var layer = layer
            layer.variation.volume *= 0.75
            return layer
        }, background)
    }

    /// 다른 느낌으로: 전체를 반음 둘씩 낮추거나 높인다(위아래 한 옥타브까지).
    static func shift(_ layers: [StudioLayer], by semitones: Float) -> [StudioLayer] {
        layers.map { layer in
            var layer = layer
            layer.variation.pitch = min(max(layer.variation.pitch + semitones, -12), 12)
            return layer
        }
    }

    /// 같은 분류의 다른 소리로 바꾼다 — 조절해 둔 값은 그대로 가져간다. 바꿀 것이 없으면 nil.
    static func swap(_ layers: [StudioLayer], at index: Int, siblings: [AudioFilter]) -> [StudioLayer]? {
        guard layers.indices.contains(index) else { return nil }
        let taken = Set(layers.map(\.filter))
        let start = siblings.firstIndex(of: layers[index].filter) ?? -1
        let next = (1...max(siblings.count, 1)).lazy
            .map { siblings.isEmpty ? layers[index].filter : siblings[(start + $0) % siblings.count] }
            .first { !taken.contains($0) }
        guard let next else { return nil }
        var layers = layers
        layers[index] = StudioLayer(filter: next, category: layers[index].category, variation: layers[index].variation)
        return layers
    }
}

// MARK: - Studio View

struct SoundStudioView: View {
    @EnvironmentObject var viewModel: CustomSoundViewModel
    @ObservedObject private var audioManager = AudioEngineManager.shared   // 실시간 출력 음량(파형용)
    @Environment(\.dismiss) var dismiss
    /// 색 없이 구별 — 고른 배경음을 색 반전만이 아니라 체크 표시로도 보여 준다.
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 고칠 소리. 없으면 빈 화면에서 새로 만든다.
    private let source: CustomSound?
    @State private var didLoadSource = false

    init(source: CustomSound? = nil) {
        self.source = source
    }

    /// 내가 만든 소리를 고치는 중이면 그 소리 — 저장하면 덮어쓴다. 기본 소리에서 출발했으면 nil(새로 저장).
    private var editingOwn: CustomSound? {
        source.flatMap { $0.isPreset ? nil : $0 }
    }

    // 선택 상태
    @State private var selectedBackground: BackgroundSound? = nil
    @State private var backgroundChosen = false            // "없음" 포함, 배경을 한 번이라도 골랐는지
    @State private var selectedLayers: [StudioLayer] = []
    @State private var editingFilter: AudioFilter? = nil   // 개인화 패널이 열린 효과음
    @State private var backgroundVolume: Float = 0.4
    @State private var effectsFocusToken = 0              // 배경 선택 시 효과음으로 스크롤 트리거

    // 리듬 두드리기(탭) 입력
    @State private var lastTapTime: Date? = nil
    @State private var tapGaps: [Double] = []
    @State private var dragBaseInterval: Float? = nil
    @State private var previewRestartWork: DispatchWorkItem?   // 미리듣기 재시작 디바운스

    // 새 짜임(믹서) — 설정 ▸ 앞으로 만들 기능 ▸ 새 디자인을 켰을 때. 맥은 지금 화면 그대로 둔다.
    #if os(iOS)
    @AppStorage(LeeoPreview.key("design.new")) private var newDesign = false
    #else
    private let newDesign = false
    #endif
    @State private var openGroup: String? = nil            // "소리 더하기"에서 열린 분류
    @State private var backgroundFaderOpen = false         // 배경 줄 아래 "빼기"가 열렸는지

    // 저장
    @State private var showSaveAlert = false
    @State private var soundTitle = ""
    @State private var didSave = false
    /// 고치기 전 모습들 — "되돌려 비교" 가 하나씩 꺼낸다.
    @State private var fixHistory: [FixSnapshot] = []
    private struct FixSnapshot { let layers: [StudioLayer]; let background: Float }
    /// 만들다 나간 소리 — 저장하지 않고 나가도 다음에 열면 그대로 이어진다.
    private static let draftKey = "studio.draft"

    /// 배경음 선택지: 맨 앞에 "없음"(nil) + 8개 배경음
    private var backgroundOptions: [BackgroundSound?] {
        [nil] + BackgroundSound.allCases.map { Optional($0) }
    }

    /// 효과음 카탈로그 노출 순서
    private let categoryOrder: [SoundCategory] = [.WaterDrop, .Rain, .Bird, .SingingBowl, .Ambient, .ASMR]

    var body: some View {
        ZStack {
            ScreenBackground()

            if newDesign { mixerList() } else { legacyContent() }
        }
        .navigationTitle(editingOwn?.title ?? L.Studio.title.localized)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: Self.doneButtonPlacement) {
                Button(action: {
                    // 이름을 지어 주고 시작한다 — 그대로 저장만 누르면 된다.
                    if soundTitle.isEmpty { soundTitle = suggestedTitle }
                    showSaveAlert = true
                }) {
                    if newDesign {
                        Text(L.Common.save.localized)
                            .fontWeight(.semibold)
                            .foregroundColor(canSave ? DS.Colors.accent : DS.Colors.textTertiary)
                    } else {
                        // 아이콘이 있어야 세로로 서는 툴바(아이폰 듀오)에서도 사라지지 않는다
                        Label(L.Common.done.localized, systemImage: "checkmark")
                            .font(DS.Font.headline())
                            .foregroundColor(canSave ? DS.Colors.accent : DS.Colors.textTertiary)
                    }
                }
                .disabled(!canSave)
            }
        }
        .alert(L.Alert.soundName.localized, isPresented: $showSaveAlert) {
            TextField(L.SaveView.defaultSoundName.localized, text: $soundTitle)
            Button(L.Common.cancel.localized, role: .cancel) { }
            Button(L.Common.save.localized) { saveSound() }
        }
        .onAppear(perform: loadSource)
        .onDisappear {
            keepDraft()
            viewModel.stopSound()
            AudioEngineManager.shared.stopBackground()
            AudioEngineManager.shared.stopMetering()
        }
    }

    /// 고칠 소리를 화면에 펼친다(한 번만) — 배경 · 겹친 소리 · 음량이 저장한 그대로 놓이고 바로 들린다.
    private func loadSource() {
        // 새로 만드는 중이었다면 만들다 나간 데서 이어 간다.
        guard !didLoadSource, let source = source ?? Self.draft() else { return }
        didLoadSource = true
        selectedBackground = source.backgroundSound.flatMap(BackgroundSound.from)
        backgroundVolume = source.backgroundVolume ?? backgroundVolume
        backgroundChosen = true
        // 하나짜리 소리는 겹침 목록 없이 소리 자체에 값이 들어 있다.
        var layers = source.soundLayers ?? []
        if layers.isEmpty, source.filter != .none {
            layers = [CustomSound.SoundLayer(category: source.category, filter: source.filter,
                                             audioVariation: source.audioVariation)]
        }
        // 이 화면은 같은 소리를 한 줄로만 다룬다.
        var seen: [AudioFilter] = []
        selectedLayers = layers.compactMap { layer in
            guard !seen.contains(layer.filter) else { return nil }
            seen.append(layer.filter)
            return StudioLayer(filter: layer.filter, category: layer.category, variation: layer.audioVariation)
        }
        soundTitle = editingOwn?.title ?? ""
        restartPreview()
    }

    /// 지금 화면 — 배경을 먼저 고르고 그 위에 효과음 칩을 얹는 짜임.
    @ViewBuilder
    private func legacyContent() -> some View {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: DS.Spacing.lg) {
                        // 한 번에 만들기 — 새로 만들 때만. 고칠 때는 이미 내 소리가 펼쳐져 있다.
                        if source == nil { quickSection() }

                        // 귀에 거슬릴 때 — 무언가 들리고 있을 때만.
                        if canSave { fixSection() }

                        // STEP 1 — 어디서 들리나요? (배경음)
                        backgroundSection()

                        // STEP 2 — 배경을 고르면(없음 포함) 효과음 선택지가 열린다
                        if backgroundChosen {
                            VStack(spacing: DS.Spacing.lg) {
                                if selectedBackground != nil {
                                    backgroundVolumeCard()
                                }
                                effectsSection()
                            }
                            .transition(.opacity)
                        }
                    }
                    .padding(.vertical, DS.Spacing.md)
                    .dsConstrainedWidth()
                }
                // 배경을 고를 때마다 원본 사운드(효과음) 섹션으로 포커스 이동
                .onChange(of: effectsFocusToken) { _, _ in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                        withAnimation(.easeInOut(duration: 0.45)) {
                            proxy.scrollTo("effectsTop", anchor: .top)
                        }
                    }
                }
            }
    }

    /// 완료 단추 자리 — 아이폰은 막대 오른쪽, 맥은 시트의 확인 자리.
    private static var doneButtonPlacement: ToolbarItemPlacement {
        #if os(iOS)
        .navigationBarTrailing
        #else
        .confirmationAction
        #endif
    }

    /// 저장 가능 여부: 배경음만 골라도, 효과음만 골라도 저장 가능
    private var canSave: Bool {
        selectedBackground != nil || !selectedLayers.isEmpty
    }

    // MARK: - 한 번에 만들기

    @ViewBuilder
    private func quickSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            SectionHeader(title: L.Studio.quickTitle.localized, systemIcon: "sparkles")
                .padding(.horizontal, DS.Spacing.screen)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.sm) {
                    ForEach(StudioMood.all) { mood in
                        Button { apply(mood) } label: {
                            Label(mood.titleKey.localized, systemImage: mood.icon)
                                .font(DS.Font.body().weight(.semibold))
                                .foregroundColor(DS.Colors.textPrimary)
                                .padding(.horizontal, DS.Spacing.md)
                                .padding(.vertical, DS.Spacing.sm)
                                .dsGlassPanel(radius: DS.Radius.md)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("studio.mood.\(mood.id)")
                    }
                }
                .padding(.horizontal, DS.Spacing.screen)
            }

            Text(L.Studio.quickHint.localized)
                .font(DS.Font.body())
                .foregroundColor(DS.Colors.textSecondary)
                .padding(.horizontal, DS.Spacing.screen)
        }
    }

    // MARK: - 귀에 거슬릴 때

    @ViewBuilder
    private func fixSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            SectionHeader(title: L.Studio.fixTitle.localized, systemIcon: "ear")
                .padding(.horizontal, DS.Spacing.screen)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DS.Spacing.sm) {
                    if !fixHistory.isEmpty {
                        fixChip(L.Studio.fixUndo, icon: "arrow.uturn.backward", id: "undo") {
                            guard let last = fixHistory.popLast() else { return }
                            selectedLayers = last.layers
                            backgroundVolume = last.background
                        }
                    }
                    if !selectedLayers.isEmpty {
                        fixChip(L.Studio.fixIrregular, icon: "waveform.path", id: "irregular") {
                            selectedLayers = StudioFix.loosen(selectedLayers)
                        }
                    }
                    if selectedLayers.count + (selectedBackground == nil ? 0 : 1) > 1 {
                        fixChip(L.Studio.fixBalance, icon: "speaker.wave.1.fill", id: "balance") {
                            let tamed = StudioFix.tame(selectedLayers, background: selectedBackground == nil ? nil : backgroundVolume)
                            selectedLayers = tamed.layers
                            backgroundVolume = tamed.background ?? backgroundVolume
                        }
                    }
                    if !selectedLayers.isEmpty {
                        fixChip(L.Studio.fixLower, icon: "arrow.down", id: "lower") {
                            selectedLayers = StudioFix.shift(selectedLayers, by: -2)
                        }
                        fixChip(L.Studio.fixHigher, icon: "arrow.up", id: "higher") {
                            selectedLayers = StudioFix.shift(selectedLayers, by: 2)
                        }
                        fixChip(L.Studio.fixSwap, icon: "arrow.triangle.2.circlepath", id: "swap") {
                            // 조절 패널이 열린 소리를, 없으면 마지막에 더한 소리를 바꾼다.
                            let index = selectedLayers.firstIndex { $0.filter == editingFilter } ?? selectedLayers.count - 1
                            let siblings = viewModel.filterDictionary[selectedLayers[index].category] ?? []
                            guard let swapped = StudioFix.swap(selectedLayers, at: index, siblings: siblings) else { return }
                            if editingFilter == selectedLayers[index].filter { editingFilter = swapped[index].filter }
                            selectedLayers = swapped
                        }
                    }
                }
                .padding(.horizontal, DS.Spacing.screen)
            }
        }
    }

    /// 고치는 단추 하나. 누르기 전 모습을 남겨 두어 되돌려 비교할 수 있다("되돌려 비교" 자신은 남기지 않는다).
    private func fixChip(_ titleKey: String, icon: String, id: String, change: @escaping () -> Void) -> some View {
        Button {
            let before = FixSnapshot(layers: selectedLayers, background: backgroundVolume)
            let count = fixHistory.count
            change()
            if id != "undo", fixHistory.count == count,
               before.layers != selectedLayers || before.background != backgroundVolume {
                fixHistory.append(before)
            }
            Haptics.selection()
            restartPreview()
        } label: {
            Label(titleKey.localized, systemImage: icon)
                .font(DS.Font.body().weight(.semibold))
                .foregroundColor(DS.Colors.textPrimary)
                .padding(.horizontal, DS.Spacing.md)
                .padding(.vertical, DS.Spacing.sm)
                .dsGlassPanel(radius: DS.Radius.md)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("studio.fix.\(id)")
    }

    /// 분위기 하나를 누르면 배경과 소리가 한 번에 놓이고 바로 들린다. 아래에 그대로 펼쳐져 고칠 수 있다.
    private func apply(_ mood: StudioMood) {
        let pick = mood.roll()
        withAnimation(.easeInOut(duration: 0.3)) {
            selectedBackground = pick.background
            backgroundChosen = true
            editingFilter = nil
            selectedLayers = pick.filters.compactMap { filter in
                guard let category = viewModel.filterDictionary.first(where: { $0.value.contains(filter) })?.key else { return nil }
                return StudioLayer(filter: filter, category: category, variation: AudioVariation(volume: 0.6, interval: 1.0))
            }
        }
        Haptics.selection()
        restartPreview()
    }

    // MARK: - STEP 1: 어디서 들리나요? (배경음)

    @ViewBuilder
    private func backgroundSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            SectionHeader(title: L.Studio.whereHeard.localized, systemIcon: "mappin.and.ellipse")
                .padding(.horizontal, DS.Spacing.screen)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Spacing.sm),
                                GridItem(.flexible(), spacing: DS.Spacing.sm)],
                      spacing: DS.Spacing.sm) {
                ForEach(Array(backgroundOptions.enumerated()), id: \.offset) { _, bg in
                    backgroundTile(bg)
                }
            }
            .padding(.horizontal, DS.Spacing.screen)
        }
    }

    @ViewBuilder
    private func backgroundTile(_ bg: BackgroundSound?) -> some View {
        let selected = backgroundChosen && selectedBackground == bg
        let icon = bg?.icon ?? "speaker.slash.fill"
        let name = bg?.displayName ?? L.Category.none.localized   // "없음"
        Button { selectBackground(bg) } label: {
            HStack(spacing: DS.Spacing.sm) {
                ZStack {
                    Circle()
                        .fill(selected ? Color.white : DS.Colors.accentFillBottom)
                        .frame(width: 40, height: 40)
                    Image(systemName: icon)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(selected ? DS.Colors.accentFillBottom : .white)
                }
                Text(name)
                    .font(DS.Font.headline())
                    .foregroundColor(selected ? DS.Colors.onAccent : DS.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if selected && differentiateWithoutColor {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(DS.Colors.onAccent)
                        .accessibilityHidden(true)
                }
            }
            .padding(DS.Spacing.sm)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                    // 흰 글씨가 올라가므로 밝은 accent 가 아니라 진한 채움색(흰 글씨 6:1)
                    .fill(selected ? DS.Colors.accentFillBottom : DS.Colors.surface)
            )
            .shadow(color: DS.Shadow.card.color, radius: DS.Shadow.card.radius, y: DS.Shadow.card.y)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("studio.bg.\(bg?.rawValue ?? "none")")
    }

    // MARK: - 배경음 볼륨

    @ViewBuilder
    private func backgroundVolumeCard() -> some View {
        controlCard {
            HStack {
                Image(systemName: "speaker.wave.2.fill")
                    .foregroundColor(DS.Colors.accent)
                    .accessibilityHidden(true)
                Text(L.CreateSound.backgroundMusicVolume.localized)
                    .font(DS.Font.headline())
                    .foregroundColor(DS.Colors.textPrimary)
                Spacer()
                Text(Double(backgroundVolume).formatted(.percent.precision(.fractionLength(0))))
                    .font(DS.Font.headline())
                    .foregroundColor(DS.Colors.accent)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: backgroundVolume)
            }
            Slider(value: $backgroundVolume, in: 0.0...1.0, step: 0.01)
                .tint(DS.Colors.accent)
                .accessibilityLabel(L.CreateSound.backgroundMusicVolume.localized)
                .onChange(of: backgroundVolume) { _, _ in restartPreview() }
        }
    }

    // MARK: - STEP 2: 효과음 (다중 레이어)

    @ViewBuilder
    private func effectsSection() -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.md) {
            SectionHeader(title: L.CreateSound.originalSounds.localized, systemIcon: "plus.circle")
                .padding(.horizontal, DS.Spacing.screen)
                .id("effectsTop")   // 배경 선택 시 여기로 스크롤

            ForEach(categoryOrder, id: \.self) { cat in
                if let filters = viewModel.filterDictionary[cat], !filters.isEmpty {
                    VStack(alignment: .leading, spacing: DS.Spacing.xs) {
                        Text(cat.displayName)
                            .font(DS.Font.body().weight(.semibold))
                            .foregroundColor(DS.Colors.textSecondary)
                            .padding(.horizontal, DS.Spacing.screen)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: DS.Spacing.sm),
                                            GridItem(.flexible(), spacing: DS.Spacing.sm)],
                                  spacing: DS.Spacing.sm) {
                            ForEach(filters, id: \.self) { f in
                                effectTile(f, category: cat)
                            }
                        }
                        .padding(.horizontal, DS.Spacing.screen)

                        // 이 카테고리에서 개인화 패널이 열린 효과음이 있으면 바로 아래에 표시
                        if let editing = editingFilter,
                           filters.contains(editing),
                           selectedLayers.contains(where: { $0.filter == editing }) {
                            personalizationPanel(for: editing)
                                .padding(.top, DS.Spacing.xs)
                                .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func effectTile(_ filter: AudioFilter, category: SoundCategory) -> some View {
        let on = selectedLayers.contains(where: { $0.filter == filter })
        let editing = editingFilter == filter
        Button { tapEffect(filter, category: category) } label: {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: category.iconName)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(on ? DS.Colors.onAccent : DS.Colors.accent)
                    .frame(width: 20)
                Text(filter.displayName)
                    .font(DS.Font.body())
                    .foregroundColor(on ? DS.Colors.onAccent : DS.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if on {
                    Image(systemName: editing ? "slider.horizontal.3" : "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(DS.Colors.onAccent)
                }
            }
            .padding(.horizontal, DS.Spacing.sm)
            .padding(.vertical, DS.Spacing.sm)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .fill(on ? DS.Colors.accentFillBottom : DS.Colors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .stroke(Color.white.opacity(editing ? 0.7 : 0), lineWidth: 1.5)
            )
            .shadow(color: DS.Shadow.card.color, radius: DS.Shadow.card.radius, y: DS.Shadow.card.y)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(filter.displayName)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("studio.effect.\(filter.rawValue)")
    }

    // MARK: - 개인화 패널 (효과음별 볼륨·피치·간격·불규칙)

    @ViewBuilder
    private func personalizationPanel(for filter: AudioFilter) -> some View {
        if let idx = selectedLayers.firstIndex(where: { $0.filter == filter }) {
            let layer = selectedLayers[idx]
            VStack(spacing: DS.Spacing.sm) {
                // 헤더 + 제거
                HStack {
                    Image(systemName: layer.category.iconName)
                        .foregroundColor(DS.Colors.accent)
                    Text(filter.displayName)
                        .font(DS.Font.headline())
                        .foregroundColor(DS.Colors.textPrimary)
                    Spacer()
                    Button(action: { removeLayer(filter) }) {
                        Image(systemName: "trash")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(DS.Colors.danger)
                            .frame(width: 32, height: 32)
                    }
                    .accessibilityLabel(L.Common.delete.localized)
                }

                // 두드려서 리듬(재생 간격)을 정하는 탭 입력 장치 — 두드린 대로 소리가 바뀜
                rhythmPad(idx)

                sliderRow(icon: "speaker.wave.2.fill", title: L.Customize.volume.localized,
                          value: bindingVolume(idx), range: 0.1...1.0,
                          display: Double(layer.variation.volume).formatted(.percent.precision(.fractionLength(0))))

                sliderRow(icon: "tuningfork", title: L.Studio.space.localized,
                          value: bindingPitch(idx), range: -5.0...5.0,
                          display: Double(layer.variation.pitch).formatted(.number.precision(.fractionLength(1)).sign(strategy: .always())))
            }
            .padding(DS.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                    .fill(DS.Colors.surfaceSunken)
            )
            .padding(.horizontal, DS.Spacing.screen)
        }
    }

    @ViewBuilder
    private func sliderRow(icon: String, title: String, value: Binding<Float>,
                           range: ClosedRange<Float>, display: String) -> some View {
        VStack(spacing: 2) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundColor(DS.Colors.accent)
                    .frame(width: 18)
                Text(title)
                    .font(DS.Font.body())
                    .foregroundColor(DS.Colors.textSecondary)
                Spacer()
                Text(display)
                    .font(DS.Font.body().weight(.bold))
                    .foregroundColor(DS.Colors.accent)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: display)
            }
            Slider(value: value, in: range) { editing in
                if !editing { restartPreview() }   // 손을 떼면 미리듣기 갱신 (드래그 중 끊김 방지)
            }
            .tint(DS.Colors.accent)
            .accessibilityLabel(title)
            .accessibilityValue(display)
        }
    }

    // 효과음별 파라미터 바인딩 (드래그 중에는 값만 갱신, 재생은 onEditingChanged에서)
    private func bindingVolume(_ idx: Int) -> Binding<Float> {
        Binding(get: { selectedLayers[idx].variation.volume },
                set: { selectedLayers[idx].variation.volume = $0 })
    }
    private func bindingPitch(_ idx: Int) -> Binding<Float> {
        Binding(get: { selectedLayers[idx].variation.pitch },
                set: { selectedLayers[idx].variation.pitch = $0 })
    }

    // MARK: - 리듬 두드리기 입력 장치

    /// 두드려서 재생 간격(리듬)을 정하고, 좌우로 끌어 미세 조정. 두드린 대로 소리가 바뀐다.
    @ViewBuilder
    private func rhythmPad(_ idx: Int) -> some View {
        VStack(spacing: DS.Spacing.xs) {
            HStack(spacing: DS.Spacing.xs) {
                Image(systemName: "hand.tap.fill")
                    .font(.system(size: 12))
                    .foregroundColor(DS.Colors.accent)
                    .frame(width: 18)
                Text(L.Studio.interval.localized)
                    .font(DS.Font.body())
                    .foregroundColor(DS.Colors.textSecondary)
                Spacer()
                Text(String(format: "%.1f%@", selectedLayers[idx].variation.interval, L.Customize.seconds.localized))
                    .font(DS.Font.body().weight(.bold))
                    .leeoRolling(selectedLayers[idx].variation.interval)
                    .foregroundColor(DS.Colors.accent)
            }

            rhythmPadBody(idx)
        }
    }

    /// 두드리는 판 자체(파형 + 안내 한 줄). 새 짜임의 겹친 소리 줄도 이 판을 그대로 쓴다.
    @ViewBuilder
    private func rhythmPadBody(_ idx: Int) -> some View {
            ZStack {
                RoundedRectangle(cornerRadius: DS.Radius.md, style: .continuous)
                    .fill(DS.Colors.surface)
                VStack(spacing: DS.Spacing.xs) {
                    // 효과음과 싱크되는 실시간 파형 — 두드린 박자대로 소리가 날 때 튄다
                    RhythmWaveform(level: CGFloat(audioManager.outputLevel))
                        .frame(height: 46)
                        .padding(.horizontal, DS.Spacing.md)
                    Text(L.Studio.intervalHint.localized)
                        .font(DS.Font.body())
                        .foregroundColor(DS.Colors.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, DS.Spacing.sm)
                }
            }
            .frame(height: 104)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        // 좌우로 끌기 = 간격 미세 조정 (오른쪽=길게)
                        if abs(value.translation.width) > 6 {
                            if dragBaseInterval == nil {
                                dragBaseInterval = selectedLayers[idx].variation.interval
                            }
                            let base = dragBaseInterval ?? selectedLayers[idx].variation.interval
                            let delta = Float(value.translation.width) / 160.0
                            selectedLayers[idx].variation.interval = min(8.0, max(0.2, base + delta))
                        }
                    }
                    .onEnded { value in
                        if abs(value.translation.width) <= 6 {
                            registerTap(idx)        // 탭 = 리듬 두드리기
                        } else {
                            schedulePreviewRestart() // 끌기 끝 → 소리 갱신
                        }
                        dragBaseInterval = nil
                    }
            )
            // 두드리기·끌기는 VoiceOver 로 할 수 없다 — 위아래로 쓸어 0.1초씩 조절한다.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.Studio.interval.localized)
            .accessibilityValue(String(format: "%.1f%@", selectedLayers[idx].variation.interval, L.Customize.seconds.localized))
            .accessibilityAdjustableAction { direction in
                let step: Float = direction == .increment ? 0.1 : (direction == .decrement ? -0.1 : 0)
                guard step != 0 else { return }
                selectedLayers[idx].variation.interval = min(8.0, max(0.2, selectedLayers[idx].variation.interval + step))
                schedulePreviewRestart()
            }
    }

    /// 두드린 간격을 평균내어 해당 효과음의 재생 간격으로 반영
    private func registerTap(_ idx: Int) {
        Haptics.soft()   // 두드릴 때마다 가벼운 촉각
        let now = Date()
        if let last = lastTapTime {
            let gap = now.timeIntervalSince(last)
            if gap > 8.0 {
                tapGaps = []   // 8초 넘게 쉬면 새 리듬으로 (느린 박자도 입력 가능)
            } else {
                tapGaps.append(gap)
                if tapGaps.count > 4 { tapGaps.removeFirst() }
                let avg = tapGaps.reduce(0, +) / Double(tapGaps.count)
                selectedLayers[idx].variation.interval = min(8.0, max(0.2, Float(avg)))
                schedulePreviewRestart()   // 두드린 리듬으로 소리가 바뀜
            }
        }
        lastTapTime = now
    }

    /// 미리듣기 재시작 디바운스 — 두드리는 도중엔 끊기지 않고, 멈추면 새 리듬으로 재생
    private func schedulePreviewRestart(delay: Double = 0.45) {
        previewRestartWork?.cancel()
        let work = DispatchWorkItem { restartPreview() }
        previewRestartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    // MARK: - 새 짜임: 믹서 (지금 겹친 소리 + 소리 더하기)

    /// 위에는 지금 겹친 소리(한 줄 = 이름 · 음량 · 숫자), 아래에는 분류별 한 줄.
    /// 달빛 색은 "지금 울리는 것"에만, 등불 색은 "빼기"에만 쓴다.
    @ViewBuilder
    private func mixerList() -> some View {
        List {
            if canSave {
                Section {
                    if let bg = selectedBackground { backgroundFader(bg) }
                    ForEach(selectedLayers) { layerFader($0) }
                } header: {
                    Text(L.Studio.mixNow.localized)
                }
            }

            Section {
                addGroupRow(id: "background", title: L.Studio.backgroundGroup.localized,
                            count: BackgroundSound.allCases.count)
                if openGroup == "background" {
                    ForEach(BackgroundSound.allCases, id: \.self) { bg in
                        pickRow(name: bg.displayName, on: selectedBackground == bg,
                                identifier: "studio.bg.\(bg.rawValue)") { pickBackground(bg) }
                    }
                }
                ForEach(categoryOrder, id: \.self) { cat in
                    if let filters = viewModel.filterDictionary[cat], !filters.isEmpty {
                        addGroupRow(id: cat.rawValue, title: cat.displayName, count: filters.count)
                        if openGroup == cat.rawValue {
                            ForEach(filters, id: \.self) { f in
                                pickRow(name: f.displayName,
                                        on: selectedLayers.contains(where: { $0.filter == f }),
                                        identifier: "studio.effect.\(f.rawValue)") { pickEffect(f, category: cat) }
                            }
                        }
                    }
                }
            } header: {
                Text(L.Studio.addSound.localized)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    /// 겹친 소리 한 줄의 윗부분: 이름과 음량 숫자. 누르면 그 아래가 열린다.
    @ViewBuilder
    private func faderHead(name: String, volume: Float, open: Bool, toggle: @escaping () -> Void) -> some View {
        Button(action: toggle) {
            HStack(spacing: DS.Spacing.xs) {
                Text(name)
                    .font(DS.Font.body().weight(.semibold))
                    .foregroundColor(DS.Colors.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: DS.Spacing.xs)
                Text(Double(volume).formatted(.percent.precision(.fractionLength(0))))
                    .font(DS.Font.body())
                    .monospacedDigit()
                    .foregroundColor(DS.Colors.textSecondary)
                    .contentTransition(.numericText())
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .rotationEffect(.degrees(open ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func removeButton(_ action: @escaping () -> Void) -> some View {
        Button(L.Studio.remove.localized, action: action)
            .buttonStyle(.borderless)
            .font(DS.Font.body())
            .foregroundColor(DS.Colors.warm)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }

    @ViewBuilder
    private func backgroundFader(_ bg: BackgroundSound) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            faderHead(name: bg.displayName, volume: backgroundVolume, open: backgroundFaderOpen) {
                withAnimation(.easeInOut(duration: 0.2)) { backgroundFaderOpen.toggle() }
            }
            Slider(value: $backgroundVolume, in: 0.0...1.0) { editing in
                if !editing { restartPreview() }
            }
            .tint(DS.Colors.accent)
            .accessibilityLabel("\(bg.displayName), \(L.Customize.volume.localized)")
            if backgroundFaderOpen {
                removeButton { pickBackground(bg) }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DS.Colors.separator)
    }

    @ViewBuilder
    private func layerFader(_ layer: StudioLayer) -> some View {
        let open = editingFilter == layer.filter
        VStack(alignment: .leading, spacing: DS.Spacing.xs) {
            faderHead(name: layer.filter.displayName, volume: layer.variation.volume, open: open) {
                withAnimation(.easeInOut(duration: 0.2)) { editingFilter = open ? nil : layer.filter }
            }
            Slider(value: layerBinding(layer.filter, \.volume, fallback: 0.7), in: 0.1...1.0) { editing in
                if !editing { restartPreview() }
            }
            .tint(DS.Colors.accent)
            .accessibilityLabel("\(layer.filter.displayName), \(L.Customize.volume.localized)")

            if open, let idx = selectedLayers.firstIndex(where: { $0.filter == layer.filter }) {
                faderDetailLabel(L.Studio.interval.localized,
                                 value: String(format: "%.1f%@", layer.variation.interval, L.Customize.seconds.localized))
                rhythmPadBody(idx)

                faderDetailLabel(L.Studio.space.localized,
                                 value: Double(layer.variation.pitch)
                                    .formatted(.number.precision(.fractionLength(1)).sign(strategy: .always())))
                Slider(value: layerBinding(layer.filter, \.pitch, fallback: 0), in: -5.0...5.0) { editing in
                    if !editing { restartPreview() }
                }
                .tint(DS.Colors.accent)
                .accessibilityLabel(L.Studio.space.localized)

                removeButton { removeLayer(layer.filter) }
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DS.Colors.separator)
    }

    @ViewBuilder
    private func faderDetailLabel(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Text(value).monospacedDigit()
        }
        .font(DS.Font.body())
        .foregroundColor(DS.Colors.textSecondary)
        .padding(.top, DS.Spacing.xxs)
    }

    /// 줄이 사라지는 순간에도 안전한 바인딩 — 자리(index)가 아니라 소리(filter)로 찾는다.
    private func layerBinding(_ filter: AudioFilter, _ keyPath: WritableKeyPath<AudioVariation, Float>,
                              fallback: Float) -> Binding<Float> {
        Binding(get: { selectedLayers.first(where: { $0.filter == filter })?.variation[keyPath: keyPath] ?? fallback },
                set: { value in
                    if let i = selectedLayers.firstIndex(where: { $0.filter == filter }) {
                        selectedLayers[i].variation[keyPath: keyPath] = value
                    }
                })
    }

    /// "소리 더하기"의 분류 한 줄. 누르면 그 분류의 소리가 아래에 열린다(한 번에 하나).
    @ViewBuilder
    private func addGroupRow(id: String, title: String, count: Int) -> some View {
        let open = openGroup == id
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { openGroup = open ? nil : id }
        } label: {
            HStack(spacing: DS.Spacing.xs) {
                Text(title)
                    .font(DS.Font.body())
                    .foregroundColor(DS.Colors.textPrimary)
                Spacer(minLength: DS.Spacing.xs)
                Text("\(count)")
                    .font(DS.Font.body())
                    .monospacedDigit()
                    .foregroundColor(DS.Colors.textSecondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(DS.Colors.textTertiary)
                    .rotationEffect(.degrees(open ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DS.Colors.separator)
        .accessibilityLabel(title)
        .accessibilityValue("\(count)")
        .accessibilityIdentifier("studio.group.\(id)")
    }

    /// 열린 분류 안의 소리 한 줄. 겹쳐 둔 소리는 달빛 색과 체크로 보인다. 다시 누르면 빠진다.
    @ViewBuilder
    private func pickRow(name: String, on: Bool, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: DS.Spacing.xs) {
                Text(name)
                    .font(DS.Font.body())
                    .foregroundColor(on ? DS.Colors.accent : DS.Colors.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DS.Spacing.xs)
                if on {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(DS.Colors.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, DS.Spacing.lg)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(Color.clear)
        .listRowSeparatorTint(DS.Colors.separator)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(identifier)
    }

    /// 배경은 하나만. 같은 배경을 다시 누르면 빠진다.
    private func pickBackground(_ bg: BackgroundSound) {
        withAnimation(.easeInOut(duration: 0.2)) {
            selectedBackground = (selectedBackground == bg) ? nil : bg
            backgroundChosen = true
            backgroundFaderOpen = false
        }
        restartPreview()
    }

    /// 안 겹쳤으면 더하고, 겹쳐 있으면 뺀다.
    private func pickEffect(_ filter: AudioFilter, category: SoundCategory) {
        if selectedLayers.contains(where: { $0.filter == filter }) {
            withAnimation(.easeInOut(duration: 0.2)) { removeLayer(filter) }
        } else {
            withAnimation(.easeInOut(duration: 0.2)) {
                selectedLayers.append(StudioLayer(filter: filter, category: category,
                                                  variation: AudioVariation(volume: 0.7, interval: 1.0)))
            }
            restartPreview()
        }
    }

    // MARK: - Actions

    private func selectBackground(_ bg: BackgroundSound?) {
        withAnimation(.easeInOut(duration: 0.3)) {
            selectedBackground = bg
            backgroundChosen = true
        }
        restartPreview()
        effectsFocusToken += 1   // 원본 사운드 섹션으로 포커스 이동
    }

    /// 효과음 탭: 안 골랐으면 추가하고 패널 열기, 골랐으면 패널 열고/닫기 (제거는 패널의 휴지통)
    private func tapEffect(_ filter: AudioFilter, category: SoundCategory) {
        if selectedLayers.contains(where: { $0.filter == filter }) {
            withAnimation(.easeInOut(duration: 0.2)) {
                editingFilter = (editingFilter == filter) ? nil : filter
            }
        } else {
            let layer = StudioLayer(filter: filter, category: category,
                                    variation: AudioVariation(volume: 0.7, interval: 1.0))
            selectedLayers.append(layer)
            withAnimation(.easeInOut(duration: 0.2)) { editingFilter = filter }
            restartPreview()
        }
    }

    private func removeLayer(_ filter: AudioFilter) {
        selectedLayers.removeAll { $0.filter == filter }
        if editingFilter == filter { editingFilter = nil }
        restartPreview()
    }

    /// 현재 선택으로 CustomSound 구성
    private func buildSound(title: String) -> CustomSound {
        let layers = selectedLayers.map { l in
            CustomSound.SoundLayer(category: l.category, filter: l.filter, audioVariation: l.variation)
        }
        let main = selectedLayers.first
        return CustomSound(
            title: title,
            category: main?.category ?? .none,
            variation: main?.variation ?? AudioVariation(),
            filter: main?.filter ?? .none,
            color: "",
            backgroundSound: selectedBackground?.rawValue,
            backgroundVolume: selectedBackground != nil ? backgroundVolume : nil,
            soundLayers: layers.count > 1 ? layers : nil
        )
    }

    /// 미리듣기: 배경음만 골라도 바로 들리고, 효과음을 더하면 함께 재생된다.
    private func restartPreview() {
        guard selectedBackground != nil || !selectedLayers.isEmpty else {
            viewModel.stopSound()
            AudioEngineManager.shared.stopBackground()
            AudioEngineManager.shared.stopMetering()
            return
        }
        viewModel.play(with: buildSound(title: "Preview"))
        AudioEngineManager.shared.startMetering()   // 파형 동기화를 위한 실시간 음량 측정
    }

    /// 지어 주는 이름 — 배경과 겹친 소리 이름을 이어 붙인다("비 · 부엉이").
    private var suggestedTitle: String {
        let names = [selectedBackground?.displayName].compactMap { $0 } + selectedLayers.prefix(2).map(\.filter.displayName)
        return names.joined(separator: " · ")
    }

    private static func draft() -> CustomSound? {
        UserDefaults.standard.data(forKey: draftKey).flatMap { try? JSONDecoder().decode(CustomSound.self, from: $0) }
    }

    /// 새로 만들다 저장하지 않고 나가면 담아 둔다. 저장했거나 비웠으면 지운다.
    private func keepDraft() {
        guard source == nil else { return }
        if canSave, !didSave, let data = try? JSONEncoder().encode(buildSound(title: "")) {
            UserDefaults.standard.set(data, forKey: Self.draftKey)
        } else {
            UserDefaults.standard.removeObject(forKey: Self.draftKey)
        }
    }

    private func saveSound() {
        didSave = true
        viewModel.stopSound()
        AudioEngineManager.shared.stopBackground()
        let title = soundTitle.isEmpty ? L.SaveView.defaultSoundName.localized : soundTitle
        let sound = buildSound(title: title)
        if let editingOwn {
            viewModel.replace(editingOwn, with: sound)
        } else {
            viewModel.customSounds.append(sound)
            AnalyticsManager.shared.log(.soundSave(layerCount: sound.soundLayers?.count ?? 1,
                                                   hasBackground: sound.backgroundSound != nil))
        }
        Haptics.success()
        // 화면이 닫히며 보관함으로 돌아가는 것만으로는 저장됐는지 알 수 없다 — 말로 알린다.
        AccessibilityNotification.Announcement(
            String(format: L.Announce.soundSaved.localized, title)
        ).post()
        soundTitle = ""
        dismiss()
    }

    // MARK: - Helper

    @ViewBuilder
    private func controlCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: DS.Spacing.sm) {
            content()
        }
        .padding(DS.Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: DS.Radius.lg, style: .continuous)
                .fill(DS.Colors.surface)
        )
        .shadow(color: DS.Shadow.card.color, radius: DS.Shadow.card.radius, y: DS.Shadow.card.y)
        .padding(.horizontal, DS.Spacing.screen)
    }
}

// MARK: - Rhythm Waveform (효과음과 싱크되는 실시간 파형)

/// 실시간 출력 음량(level 0~1)에 반응하는 막대 파형. 두드린 박자대로 소리가 날 때 튄다.
struct RhythmWaveform: View {
    var level: CGFloat
    private let bars = 9

    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<bars, id: \.self) { i in
                    let phase = Double(i) * 0.7
                    let wobble = 0.45 + 0.55 * (0.5 + 0.5 * sin(t * 3.0 + phase))
                    let amp = max(0.05, level)
                    let h = 5 + amp * 38 * CGFloat(wobble)
                    Capsule()
                        .fill(DS.Colors.accent.opacity(0.4 + Double(amp) * 0.6))
                        .frame(width: 4, height: max(5, h))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }
}
