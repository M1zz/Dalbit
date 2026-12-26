//
//  SoundIntents.swift
//  Dalbit
//
//  누운 채로 말로 튼다.
//   - "달빛으로 빗소리 틀어줘": 내가 만든 소리나 기본 소리를 이름으로 골라 튼다.
//   - "달빛 꺼줘": 천천히 줄이며 끈다.
//
//  내가 만든 소리는 Spotlight 에 색인해 Siri 가 이름으로 찾게 한다. 기본 소리는 고정 목록이라 색인하지 않는다.
//

import AppIntents
import CoreSpotlight
import Foundation

struct DalbitSoundEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(
        name: LocalizedStringResource("소리", comment: "Siri: a sleep sound")
    )
    static let defaultQuery = DalbitSoundQuery()

    /// "custom:<UUID>" 또는 "preset:<id>"
    let id: String
    let title: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(title)") }

    /// 내가 만든 소리가 먼저, 그다음 기본 소리.
    static func all() -> [DalbitSoundEntity] {
        let custom = UserDefaultsManager.shared.customSounds.map {
            DalbitSoundEntity(id: "custom:\($0.id.uuidString)", title: $0.title)
        }
        let presets = PresetSound.allPresets.map { DalbitSoundEntity(id: "preset:\($0.id)", title: $0.localizedName) }
        return custom + presets
    }

    /// 실제로 틀 소리. 기본 소리는 앱처럼 CustomSound 로 바꿔 튼다.
    func sound() -> CustomSound? {
        if id.hasPrefix("custom:"), let uuid = UUID(uuidString: String(id.dropFirst("custom:".count))) {
            return UserDefaultsManager.shared.customSounds.first { $0.id == uuid }
        }
        if id.hasPrefix("preset:") {
            let presetID = String(id.dropFirst("preset:".count))
            return PresetSound.allPresets.first { $0.id == presetID }?.toCustomSound()
        }
        return nil
    }
}

extension DalbitSoundEntity: IndexedEntity {}

extension DalbitSoundEntity {
    /// 내가 만든 소리만 다시 색인한다. 앱을 열 때 · 뒤로 보낼 때 부른다.
    static func reindex() async {
        let mine = all().filter { $0.id.hasPrefix("custom:") }
        let index = CSSearchableIndex.default()
        try? await index.deleteAppEntities(ofType: DalbitSoundEntity.self)
        try? await index.indexAppEntities(mine)
    }
}

struct DalbitSoundQuery: EntityStringQuery {
    func entities(for identifiers: [String]) async throws -> [DalbitSoundEntity] {
        let wanted = Set(identifiers)
        return DalbitSoundEntity.all().filter { wanted.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [DalbitSoundEntity] {
        DalbitSoundEntity.all().filter { $0.title.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [DalbitSoundEntity] {
        DalbitSoundEntity.all()
    }
}

/// Siri 가 읽어 주는 실패 이유
enum DalbitIntentError: Error, CustomLocalizedStringResourceConvertible {
    case soundMissing

    var localizedStringResource: LocalizedStringResource {
        LocalizedStringResource("그 소리를 찾지 못했어요.", comment: "Siri: the chosen sound no longer exists")
    }
}

enum DalbitPlayback {
    /// 수면 타이머로 고를 수 있는 분 (타이머 화면은 최대 12시간)
    static let minutes = 1...720

    /// 앱의 재생기로 튼다 — 화면에서 달을 누른 것과 같다. 오디오 세션 설정도 재생기가 그대로 한다.
    @MainActor
    static func play(_ sound: CustomSound, minutes: Int?) {
        let viewModel = CustomSoundViewModel.shared
        viewModel.selectedSound = sound
        viewModel.lastSound = sound
        viewModel.play(with: sound)
        if let minutes { TimerManager.shared.start(minutes: minutes) }
    }
}

/// "달빛으로 빗소리 30분 틀어 줘" — 앱을 열지 않고 뒤에서 튼다. 분을 주면 수면 타이머도 건다.
struct PlaySoundIntent: AudioPlaybackIntent {
    static let title = LocalizedStringResource("소리 틀기", comment: "Siri: play a sleep sound")
    static let description = IntentDescription(
        LocalizedStringResource("고른 소리를 틉니다. 분을 정하면 그 시간 뒤에 천천히 꺼집니다.", comment: "Siri: play sound description")
    )

    @Parameter(title: LocalizedStringResource("소리", comment: "Siri: sound parameter"),
               description: LocalizedStringResource("내가 만든 소리나 기본 소리 중 틀 소리입니다.", comment: "Siri: sound parameter description"),
               requestValueDialog: IntentDialog(LocalizedStringResource("어떤 소리를 틀까요?", comment: "Siri: ask which sound")))
    var sound: DalbitSoundEntity

    @Parameter(title: LocalizedStringResource("수면 타이머(분)", comment: "Siri: sleep timer length in minutes"),
               description: LocalizedStringResource("이 시간이 지나면 천천히 줄이며 끕니다. 비우면 계속 틉니다.", comment: "Siri: sleep timer parameter description"),
               inclusiveRange: (1, 720))
    var minutes: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$sound) 틀기") {
            \.$minutes
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<DalbitSoundEntity> & ProvidesDialog {
        guard let playable = sound.sound() else { throw DalbitIntentError.soundMissing }
        DalbitPlayback.play(playable, minutes: minutes)
        let name = sound.title
        if let minutes {
            return .result(value: sound, dialog: IntentDialog(LocalizedStringResource("\(name)를 \(minutes)분 동안 틀어요.", comment: "Siri: playing with a sleep timer. Arguments: sound, minutes")))
        }
        return .result(value: sound, dialog: IntentDialog(LocalizedStringResource("\(name)를 틀어요.", comment: "Siri: playing. Argument is the sound")))
    }

    /// 앱에서 저장한 소리를 골라 틀면 Siri 에게 알려 준다. 다음에 Siri 가 이 동작을 더 잘 고른다.
    static func donate(_ sound: CustomSound) {
        let intent = PlaySoundIntent()
        intent.sound = DalbitSoundEntity(id: "custom:\(sound.id.uuidString)", title: sound.title)
        Task { _ = try? await intent.donate() }
    }
}

/// "달빛으로 빗소리 타이머 맞춰 틀어 줘" → "몇 분 뒤에 끌까요?" → "30분".
/// 소리를 말하면 그 소리를, 아니면 지금 나오는 소리(없으면 마지막 소리)에 수면 타이머를 건다. 끝나는 시각을 돌려준다.
struct SleepTimerIntent: AudioPlaybackIntent {
    static let title = LocalizedStringResource("수면 타이머", comment: "Siri: set the sleep timer")
    static let description = IntentDescription(
        LocalizedStringResource("정한 분이 지나면 소리를 천천히 줄이며 끕니다. 소리가 꺼져 있으면 마지막 소리를 틉니다.", comment: "Siri: sleep timer description")
    )

    @Parameter(title: LocalizedStringResource("분", comment: "Siri: minutes"),
               inclusiveRange: (1, 720),
               requestValueDialog: IntentDialog(LocalizedStringResource("몇 분 뒤에 끌까요?", comment: "Siri: ask the sleep timer length")))
    var minutes: Int

    @Parameter(title: LocalizedStringResource("소리", comment: "Siri: sound parameter"),
               description: LocalizedStringResource("비우면 지금 나오는 소리에 타이머를 겁니다.", comment: "Siri: optional sound for the sleep timer"))
    var sound: DalbitSoundEntity?

    static var parameterSummary: some ParameterSummary {
        Summary("\(\.$minutes)분 뒤에 끄기") {
            \.$sound
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Date> & ProvidesDialog {
        let viewModel = CustomSoundViewModel.shared
        if let sound {
            guard let playable = sound.sound() else { throw DalbitIntentError.soundMissing }
            DalbitPlayback.play(playable, minutes: minutes)
        } else if viewModel.isPlaying {
            TimerManager.shared.start(minutes: minutes)
        } else {
            DalbitPlayback.play(viewModel.selectedSound ?? viewModel.lastSound, minutes: minutes)
        }
        let end = Date().addingTimeInterval(TimeInterval(minutes * 60))
        return .result(value: end, dialog: IntentDialog(LocalizedStringResource("\(minutes)분 뒤에 천천히 꺼져요.", comment: "Siri: sleep timer set. Argument is minutes")))
    }
}

struct StopSoundIntent: AudioPlaybackIntent {
    static let title = LocalizedStringResource("소리 끄기", comment: "Siri: stop the sleep sound")
    static let description = IntentDescription(
        LocalizedStringResource("천천히 줄이며 끕니다.", comment: "Siri: stop sound description")
    )

    @MainActor
    func perform() async throws -> some IntentResult {
        let timer = TimerManager.shared
        if timer.textTimer != nil, timer.remainingSeconds > 0 {
            // 타이머 화면의 [끄기] 와 같다 — 타이머도 함께 멈춘다
            timer.stopTimer(timerManager: timer)
        } else {
            CustomSoundViewModel.shared.stopSound()
        }
        return .result()
    }
}

struct DalbitShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlaySoundIntent(),
            phrases: ["Play something to help me sleep on \(.applicationName)", "Play \(\.$sound) on \(.applicationName)", "Play a sleep sound on \(.applicationName)"],
            shortTitle: "Play Sound",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: SleepTimerIntent(),
            phrases: ["Start the sleep timer in \(.applicationName)", "Set a sleep timer on \(.applicationName)", "Play \(\.$sound) with a sleep timer on \(.applicationName)"],
            shortTitle: "Sleep Timer",
            systemImageName: "moon.zzz"
        )
        AppShortcut(
            intent: StopSoundIntent(),
            phrases: ["Turn the sound off in \(.applicationName)", "Stop \(.applicationName)", "Turn off \(.applicationName)"],
            shortTitle: "Stop Sound",
            systemImageName: "stop.fill"
        )
    }
}
