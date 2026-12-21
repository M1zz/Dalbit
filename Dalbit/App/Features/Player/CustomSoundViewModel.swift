//
//  CustomSoundViewModel.swift
//  Dalbit
//
//  Created by Doyeon on 2023/05/25.
//

import AVFoundation
import SwiftUI

/**
 View와 직접적으로 사운드 데이터 바인딩하는 ViewModel 객체
 */
final class CustomSoundViewModel: ObservableObject {
    /// 앱 화면과 Siri 인텐트가 같은 재생기를 쓴다 (→ SoundIntents.swift).
    @MainActor static let shared = CustomSoundViewModel()
    
    // MARK: - Properties
    /// 필터가 변경되었을 때 호출될 클로저
    var isFilterChanged: (() -> Void)?
    
    private var audioEngineManager = AudioEngineManager.shared
    private var fileManager = UserFileManager.shared
    private var userDefaults = UserDefaultsManager.shared
    
    /// 각 CustomSound 객체에 대응하는 인덱스를 저장하는 사전
    private(set) var customSoundsDictionary: [Int: CustomSound] = [:]
    
    let intervalRange: [Float] = stride(from: 0.1, through: 2.0, by: 0.1).map {
        Float(String(format: "%.2f", $0)) ?? 0.0
    }
    let pitchRange: [Float] = stride(from: -5.0, through: 5.0, by: 0.5).map {
        Float(String(format: "%.2f", $0)) ?? 0.0
    }
    let volumeRange: [Float] = stride(from: 0.1, through: 1.0, by: 0.01).map {
        Float(String(format: "%.2f", $0)) ?? 0.0
    }
    
    /// 각 오디오 필터에 대한 서브 필터를 저장하는 딕셔너리
    let filterDictionary: [SoundCategory: [AudioFilter]] = [
        .WaterDrop: [.WaterDrop, .Basement, .Cave, .Pipe, .Sink],
        .SingingBowl: [.SingingBowl, .Focus, .Training, .Empty, .Vibration, .TibetanBowl, .Bell, .BowlDeep, .BowlLoud],
        .Bird: [.Bird, .Owl, .Woodpecker, .Forest, .Cuckoo, .Jungle, .ForestBird, .SpringForest],
        .Rain: [.SoftRain, .CityRain, .RainMaker],
        .Ambient: [.AmbientKeys, .Underwater, .MeditationPad, .Atmosphere, .IndigoMusic],
        .ASMR: [.Keyboard, .Camera],
    ]
  
    /// 현재 재생되는 소리
    /// - 기본값 : OriginalSound(name: "물방울", filter: .WaterDrop, category: .waterDrop)
    @Published var sound: Playable = OriginalSound(name: AudioFilter.WaterDrop.displayName, filter: .WaterDrop, category: .WaterDrop)
    
    @Published var color = ""
    @Published var searchText = ""
    @Published var isPlaying = false {
        didSet { refreshWidget() }
    }
    
    /// 현재 선택된 소리의 인덱스
    @Published var currentSoundIndex: Int = 0
    
    /// 가장 마지막에 재생된 Sound 정보
    @Published var lastSound: CustomSound {
        didSet {
            userDefaults.lastPlayedSound = lastSound
            refreshWidget()
        }
    }
    
    /// 현재 선택된 음원 저장
    @Published var selectedSound: CustomSound? = nil {
        didSet {
            if let selected = selectedSound, let index = customSoundsDictionary.first(where: { $0.value == selected })?.key {
                // 선택된 음원의 인덱스를 저장
                currentSoundIndex = index
            }
        }
    }
    
    /// UserDefaults에 저장된 커스텀 음원 배열
    @Published var customSounds: [CustomSound] = [] {
        didSet {
            UserDefaultsManager.shared.customSounds = customSounds // 변경된 커스텀 음원 배열을 UserDefaults에 저장
            customSoundsDictionary = Dictionary(uniqueKeysWithValues: zip(customSounds.indices, customSounds)) // 커스텀 음원 배열을 딕셔너리로 변환하여 저장 [배열 인덱스: 배열의 요소]
        }
    }

    /// sound의 재생 간격 저장
    @Published var interval: Float = 1.0 {
        didSet {
            audioEngineManager.audioVariation.interval = interval
        }
    }
    
    /// sound의 피치 저장
    @Published var pitch: Float = 0 {
        didSet {
            audioEngineManager.audioVariation.pitch = pitch
        }
    }
    
    /// sound의 볼륨 저장
    @Published var volume: Float = 1.0 {
        didSet {
            audioEngineManager.audioVariation.volume = volume
        }
    }
    
    /// sound의 filter 저장
    @Published var filter: AudioFilter {
        didSet {
            sound.filter = filter
            if isPlaying {
                stopSound()
                play(with: sound)
            }
        }
    }

    /// sound의 간격 변동폭 저장
    @Published var intervalVariation: Float = 0.0 {
        didSet {
            audioEngineManager.audioVariation.intervalVariation = intervalVariation
        }
    }

    /// sound의 볼륨 변동폭 저장
    @Published var volumeVariation: Float = 0.0 {
        didSet {
            audioEngineManager.audioVariation.volumeVariation = volumeVariation
        }
    }

    /// sound의 피치 변동폭 저장
    @Published var pitchVariation: Float = 0.0 {
        didSet {
            audioEngineManager.audioVariation.pitchVariation = pitchVariation
        }
    }

    @Published var filters: [AudioFilter] = []
    
    /// 현재 재생 상태에 따른 버튼 이미지 Asset 이름
    var playPauseStatusImage: String {
        isPlaying ? PlayerButton.pause.rawValue : PlayerButton.play.rawValue
    }
    
    /// 검색 텍스트에 따라 필터링된 음원 배열
    var filteredSounds: [CustomSound] {
        if searchText.isEmpty {
            return customSounds
        } else {
            return customSounds.filter { $0.title.contains(searchText) }
        }
    }

    /// 즐겨찾기한 음원 배열
    var favoriteSounds: [CustomSound] {
        customSounds.filter { $0.isFavorite }
    }

    /// 프리셋 음원 배열
    var presetSounds: [CustomSound] {
        customSounds.filter { $0.isPreset }
    }
    
    // MARK: - Initialization
    init(customSound: CustomSound? = nil, filter: AudioFilter = .none) {
        self.selectedSound = customSound
        self.filter = filter
        self.lastSound = userDefaults.lastPlayedSound
        self.filters = []
    }
    
}

// MARK: - Methods for View
extension CustomSoundViewModel {
    
    func play<T: Playable>(with sound: T) {
        if !isPlaying {
            isPlaying = true
        }
        audioEngineManager.play(with: sound)

        // 청취 세션 시작 — 곡을 넘긴 것이면 직전 세션을 확정하고 새로 연다.
        ListeningTracker.shared.begin()

        // CustomSound인 경우 재생 통계 업데이트
        if let customSound = sound as? CustomSound {
            updatePlayStatistics(customSound)
            // 보관함에 있는 소리만 "마지막에 듣던 소리"로 남긴다 — 다음에 앱을 열면 이 소리로 시작한다.
            // (만들기 화면의 미리듣기는 저장 전이라 남기지 않는다.)
            if let saved = customSounds.first(where: { $0.id == customSound.id }) { lastSound = saved }
            AnalyticsManager.shared.log(.soundPlay(title: customSound.title, isLayered: customSound.isLayeredSound))
        }
    }

    /// 재생 정지.
    /// - Parameter reason: 왜 멈췄는지. **효용 집계가 이 값 하나로 갈린다** — 직접 껐다면
    ///   깨어 있었다는 뜻이고, 타이머가 끝까지 갔다면 잠들었을 가능성이 높다.
    ///   기본값이 `.userStopped` 이므로 타이머 경로는 반드시 이유를 넘겨야 한다.
    func stopSound(reason: ListeningEndReason = .userStopped) {
        if isPlaying {
            isPlaying = false
            AnalyticsManager.shared.log(.soundStop)
        }
        ListeningTracker.shared.end(reason: reason)
        // 뚝 끊기지 않도록 페이드 아웃 후 정지
        audioEngineManager.masterFadeOutAndStop(duration: 1.0)
    }
    
    /// 위젯의 달에 소리 이름과 지금 나오는 중인지를 넘긴다 (→ MoonState.swift). 맥은 메뉴 막대가 그 자리다.
    func refreshWidget() {
        #if os(iOS)
        MoonState.save(MoonState(title: (selectedSound ?? lastSound).title, isPlaying: isPlaying))
        #endif
    }

    /// 다른 앱이 넘긴 일을 받는다 — `com.leeo.lullabyrecipe://handoff/play`.
    /// 달을 한 번 누른 것과 같다: 골라 둔(없으면 마지막) 소리를 튼다. 이미 나오고 있으면 그대로 둔다(끄지 않는다).
    /// 소리 목록이 아직 비어 있으면 막 켜지는 중이다 — 홈이 뜨면서 스스로 틀기 때문에 여기서는 손대지 않는다.
    func handoff(_ url: URL) {
        guard url.scheme?.lowercased() == "com.leeo.lullabyrecipe",
              url.host == "handoff", url.path == "/play" else { return }
        guard !isPlaying, !customSounds.isEmpty else { return }
        let sound = selectedSound ?? lastSound
        selectedSound = sound
        play(with: sound)
    }

    func loadSound() {
        customSounds = userDefaults.customSounds
    }

    // MARK: - 친구에게 권하기 (→ ClipInvite.swift)

    /// 이 소리를 담은 링크 — 받은 사람은 앱 없이(앱 클립) 듣고, 앱이 있으면 앱에서 그대로 듣는다.
    func invite(for sound: CustomSound) -> ClipInvite {
        var layers = (sound.soundLayers ?? []).map { "\($0.category.rawValue).\($0.filter.rawValue)" }
        if layers.isEmpty, sound.filter != .none { layers = ["\(sound.category.rawValue).\(sound.filter.rawValue)"] }
        return ClipInvite(layers: layers, background: sound.backgroundSound, title: sound.title)
    }

    /// 링크에 담긴 소리. 이 앱이 모르는 소리 이름은 버린다. 틀 것이 하나도 없으면 nil.
    func customSound(from invite: ClipInvite) -> CustomSound? {
        let layers: [CustomSound.SoundLayer] = invite.layers.compactMap { name in
            let parts = name.split(separator: ".", maxSplits: 1).map(String.init)
            guard parts.count == 2, let category = SoundCategory(rawValue: parts[0]),
                  let filter = AudioFilter(rawValue: parts[1]), filter != .none else { return nil }
            return .init(category: category, filter: filter)
        }
        let background = invite.background.flatMap(BackgroundSound.from)?.rawValue
        guard !layers.isEmpty || background != nil else { return nil }
        return CustomSound(title: invite.title ?? "", category: layers.first?.category ?? .none,
                           backgroundSound: background, backgroundVolume: background == nil ? nil : 0.5,
                           soundLayers: layers.isEmpty ? nil : layers)
    }

    /// 친구가 보낸 링크로 열렸다 — 그 소리를 튼다(보관함에는 넣지 않는다).
    func open(_ invite: ClipInvite?) {
        guard let invite, let sound = customSound(from: invite) else { return }
        selectedSound = sound
        play(with: sound)
    }
    
    func playPreviousSound() {
        if currentSoundIndex > 0 {
            currentSoundIndex -= 1
            if let previousSound = customSoundsDictionary[currentSoundIndex] {
                selectedSound = previousSound
                play(with: previousSound)
            }
        }
    }
    
    func playNextSound() {
        if currentSoundIndex < customSounds.count - 1 {
            currentSoundIndex += 1
            if let nextSound = customSoundsDictionary[currentSoundIndex] {
                selectedSound = nextSound
                play(with: nextSound)
            }
        }
    }
}

// MARK: - Methods for Model
extension CustomSoundViewModel {
    
    func remove(at index: Int) {
        var customSounds = userDefaults.customSounds
        // 화면의 목록과 저장본이 어긋나 있으면(다른 창 · 단축어가 먼저 지움) 없는 자리를 지우다 죽는다.
        guard customSounds.indices.contains(index) else { loadSound(); return }
        let removedSound = customSounds[index]
        // 파일도 함께 삭제
        fileManager.deleteCustomSound(title: removedSound.title)
        customSounds.remove(at: index)
        userDefaults.customSounds = customSounds
        loadSound()

        AnalyticsManager.shared.log(.soundDelete)
    }

    /// 만들기 화면에서 고친 내용으로 덮어쓴다. 같은 소리다 — id · 즐겨찾기 · 재생 기록은 그대로 둔다.
    func replace(_ sound: CustomSound, with edited: CustomSound) {
        guard let index = customSounds.firstIndex(where: { $0.id == sound.id }) else {
            customSounds.append(edited)
            return
        }
        var updated = customSounds[index]
        // 예전 방식으로 저장한 소리는 제목으로 된 파일이 따로 있다. 내용이 달라졌으니 지운다.
        fileManager.deleteCustomSound(title: updated.title)
        updated.title = edited.title
        updated.category = edited.category
        updated.audioVariation = edited.audioVariation
        updated.filter = edited.filter
        updated.color = edited.color
        updated.backgroundSound = edited.backgroundSound
        updated.backgroundVolume = edited.backgroundVolume
        updated.soundLayers = edited.soundLayers
        customSounds[index] = updated
        // 달이 쥐고 있는 것은 복사본이다 — 그대로 두면 고치기 전 소리가 나온다.
        if selectedSound?.id == updated.id { selectedSound = updated }
        if lastSound.id == updated.id { lastSound = updated }
    }

    /// 샘플 데이터 생성 (테스트용)
    func createSampleData() {
        let sampleSounds: [(String, SoundCategory, AudioFilter, AudioVariation, String)] = [
            (L.Sample.morningMeditation.localized, .Bird, .Forest, AudioVariation(volume: 0.5, pitch: -1.0, interval: 1.8), "C8E6C9"),
            (L.Sample.focusTime.localized, .WaterDrop, .WaterDrop, AudioVariation(volume: 0.7, pitch: 0.5, interval: 0.8), "D0E3F0"),
            (L.Sample.sleepHelper.localized, .SingingBowl, .Empty, AudioVariation(volume: 0.4, pitch: -1.5, interval: 2.0), "F5C89B"),
            (L.Sample.rainFeeling.localized, .WaterDrop, .Sink, AudioVariation(volume: 0.8, pitch: -1.5, interval: 0.6), "A8C8E0"),
            (L.Sample.calmNight.localized, .Bird, .Owl, AudioVariation(volume: 0.6, pitch: -0.5, interval: 1.5), "9EC49A"),
            (L.Sample.caveWater.localized, .WaterDrop, .Cave, AudioVariation(volume: 0.6, pitch: -2.0, interval: 1.5), "B8D4E8"),
            (L.Sample.meditationBell.localized, .SingingBowl, .SingingBowl, AudioVariation(volume: 0.5, pitch: 0.0, interval: 1.2), "FFD4A3"),
            (L.Sample.dawnBirds.localized, .Bird, .Cuckoo, AudioVariation(volume: 0.5, pitch: -0.5, interval: 1.5), "ACD6A6"),
            (L.Sample.restTime.localized, .SingingBowl, .Focus, AudioVariation(volume: 0.6, pitch: -0.5, interval: 1.8), "FDD0A8"),
            (L.Sample.natureSound.localized, .Bird, .Woodpecker, AudioVariation(volume: 0.7, pitch: 0.0, interval: 1.0), "B5D8A7")
        ]

        var customSounds = userDefaults.customSounds

        for (title, category, filter, variation, color) in sampleSounds {
            // 중복 체크
            if customSounds.contains(where: { $0.title == title }) {
                continue
            }

            let customSound = CustomSound(
                title: title,
                category: category,
                variation: variation,
                filter: filter,
                color: color
            )

            // 파일 저장
            if fileManager.saveCustomSound(customSound) {
                customSounds.append(customSound)
            }
        }

        userDefaults.customSounds = customSounds
        loadSound()
    }

}

extension CustomSoundViewModel {

    func setSelectedSound(_ selectedSound: CustomSound) {
        self.selectedSound = selectedSound
        self.sound = selectedSound
    }

}

// MARK: - 보관함 순서

/// 보관함의 한 묶음.
struct LibrarySection: Identifiable {
    /// "favorites" · "mine" · "recent" · 기본 소리 분류 이름. 화면이 묶음을 가려낼 때 쓴다.
    let id: String
    let title: String
    let sounds: [CustomSound]

    static let mineID = "mine"
}

extension CustomSoundViewModel {

    /// 보관함 순서 — 꺼내 쓸 것이 위에 온다:
    /// 즐겨찾기 → 내가 만든 소리 → 최근 들은 기본 소리 → 나머지 기본 소리(분류별). 한 소리는 한 번만 나온다.
    var librarySections: [LibrarySection] {
        let favorites = customSounds.filter(\.isFavorite)
        let mine = customSounds.filter { !$0.isPreset && !$0.isFavorite }
        let presets = customSounds.filter { $0.isPreset && !$0.isFavorite }
        let recent = presets
            .compactMap { sound in sound.lastPlayed.map { (sound, $0) } }
            .sorted { $0.1 > $1.1 }
            .prefix(Self.recentCount)
            .map(\.0)
        let rest = presets.filter { preset in !recent.contains { $0.id == preset.id } }
        let byCategory = Dictionary(grouping: rest) { preset in
            PresetSound.allPresets.first { $0.localizedName == preset.title }?.category ?? .sleep
        }
        var sections = [
            LibrarySection(id: "favorites", title: L.A11y.favorite.localized, sounds: favorites),
            LibrarySection(id: LibrarySection.mineID, title: L.Listen.mySounds.localized, sounds: mine),
            LibrarySection(id: "recent", title: L.Listen.recentlyPlayed.localized, sounds: recent)
        ]
        sections += PresetCategory.allCases.map {
            LibrarySection(id: $0.rawValue, title: $0.displayName, sounds: byCategory[$0] ?? [])
        }
        return sections.filter { !$0.sounds.isEmpty }
    }

    static let recentCount = 5

    /// 달을 굴려 넘기는 순서 — 즐겨찾기 → 내가 만든 소리 → 기본 소리.
    /// "최근"은 넣지 않는다: 들을 때마다 순서가 바뀌어, 굴리는 도중에 제자리를 맴돌게 된다.
    var playOrder: [CustomSound] {
        customSounds.filter(\.isFavorite)
            + customSounds.filter { !$0.isPreset && !$0.isFavorite }
            + customSounds.filter { $0.isPreset && !$0.isFavorite }
    }
}

// MARK: - Favorites & Presets
extension CustomSoundViewModel {

    /// 즐겨찾기 토글
    func toggleFavorite(_ sound: CustomSound) {
        guard let index = customSounds.firstIndex(where: { $0.id == sound.id }) else {
            return
        }

        customSounds[index].isFavorite.toggle()
        userDefaults.customSounds = customSounds
        AnalyticsManager.shared.log(.favoriteToggle(isOn: customSounds[index].isFavorite))
        loadSound()
    }

    /// 프리셋 사운드 로드 (앱 최초 실행 시)
    func loadPresetSounds() {
        // 프리셋 세트를 바꿀 때마다 올린다. 이 값이 저장된 값보다 크면 기존 설치에서도 프리셋을 다시 시드한다.
        // v2: 프리셋 목록을 brain_massage 미디 조합(+Space)으로 교체
        // v3: 굴리기 리스트를 우주 앰비언트 베이스 음악으로 교체 (brain_massage 제외, Space 유지)
        let currentPresetVersion = 3
        var customSounds = userDefaults.customSounds

        // 프리셋 제목·설명은 시드 시점의 언어로 굳어져 저장된다.
        // 언어가 바뀌면 그대로 두었을 때 UI만 새 언어가 되어 한/영이 섞이므로 다시 시드한다.
        let currentLanguage = Bundle.main.preferredLocalizations.first ?? "ko"

        let hasPresets = customSounds.contains(where: { $0.isPreset })
        // 최신 프리셋이 같은 언어로 이미 시드되어 있으면 스킵
        if hasPresets
            && userDefaults.presetSeedVersion >= currentPresetVersion
            && userDefaults.presetSeedLanguage == currentLanguage {
            return
        }

        // 오래된 프리셋 제거 (사용자가 직접 만든 사운드는 보존)
        customSounds.removeAll { $0.isPreset }

        // 최신 프리셋 시드 (파일 저장은 하지 않음 · 메모리에만 존재)
        for preset in PresetSound.allPresets {
            var customSound = preset.toCustomSound()
            customSound.isPreset = true
            customSounds.append(customSound)
        }

        userDefaults.customSounds = customSounds
        userDefaults.presetSeedVersion = currentPresetVersion
        userDefaults.presetSeedLanguage = currentLanguage
        loadSound()
    }

    /// 재생 시 통계 업데이트
    func updatePlayStatistics(_ sound: CustomSound) {
        guard let index = customSounds.firstIndex(where: { $0.id == sound.id }) else {
            return
        }

        customSounds[index].playCount += 1
        customSounds[index].lastPlayed = Date()
        userDefaults.customSounds = customSounds
    }

    /// 현재 시간대에 맞는 스마트 추천 사운드 (최대 3개)
    func getSmartRecommendations() -> [CustomSound] {
        let hour = Calendar.current.component(.hour, from: Date())

        // 시간대별 추천 카테고리
        let recommendedCategories: [PresetCategory]
        switch hour {
        case 6..<12:  // 아침 (6시-12시)
            recommendedCategories = [.meditation, .nature, .focus]
        case 12..<18: // 오후 (12시-6시)
            recommendedCategories = [.focus, .nature]
        case 18..<22: // 저녁 (6시-10시)
            recommendedCategories = [.meditation, .rain, .nature]
        default:      // 밤 (10시-6시)
            recommendedCategories = [.sleep, .rain]
        }

        // 해당 카테고리의 프리셋 찾기
        let categoryPresets = PresetSound.allPresets.filter { preset in
            recommendedCategories.contains(preset.category)
        }

        // 사용자의 재생 이력이 있으면 이를 고려
        let userFavorites = customSounds.filter { $0.isFavorite }
        let recentlyPlayed = customSounds
            .filter { $0.lastPlayed != nil }
            .sorted { ($0.playCount, $0.lastPlayed!) > ($1.playCount, $1.lastPlayed!) }
            .prefix(2)

        // 추천 목록 구성: 즐겨찾기 1개 + 최근 재생 1개 + 시간대별 프리셋 1개
        var recommendations: [CustomSound] = []

        // 1. 즐겨찾기 중 하나
        if let favorite = userFavorites.randomElement() {
            recommendations.append(favorite)
        }

        // 2. 최근 재생한 사운드 중 하나
        if let recent = recentlyPlayed.first, !recommendations.contains(where: { $0.id == recent.id }) {
            recommendations.append(recent)
        }

        // 3. 시간대별 프리셋 중 하나
        if let preset = categoryPresets.randomElement() {
            let presetCustomSound = preset.toCustomSound()
            if !recommendations.contains(where: { $0.title == presetCustomSound.title }) {
                recommendations.append(presetCustomSound)
            }
        }

        // 추천이 부족하면 인기 프리셋으로 채우기
        while recommendations.count < 3 && recommendations.count < categoryPresets.count {
            if let preset = categoryPresets.randomElement() {
                let presetCustomSound = preset.toCustomSound()
                if !recommendations.contains(where: { $0.title == presetCustomSound.title }) {
                    recommendations.append(presetCustomSound)
                }
            }
        }

        return Array(recommendations.prefix(3))
    }
}
