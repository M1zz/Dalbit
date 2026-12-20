import XCTest
@testable import Dalbit

/// 홈 화면 위젯의 달 (→ MoonState.swift)
@MainActor final class MoonStateTests: XCTestCase {
    func testWidgetFollowsThePlayer() {
        let player = CustomSoundViewModel()
        player.isPlaying = true
        XCTAssertEqual(MoonState.load(), MoonState(title: player.lastSound.title, isPlaying: true))
        player.isPlaying = false
        XCTAssertEqual(MoonState.load()?.isPlaying, false)
    }

    /// 위젯은 "마지막에 들은 소리"를 튼다 — 다시 켜도 목록의 첫 소리로 돌아가지 않는다.
    func testLastSoundSurvivesRelaunch() {
        let defaults = UserDefaultsManager.shared
        let (sounds, last) = (defaults.customSounds, defaults.lastPlayedSound)
        defer { defaults.customSounds = sounds; defaults.lastPlayedSound = last }
        let a = CustomSound(), b = CustomSound()
        defaults.customSounds = [a, b]
        defaults.lastPlayedSound = b
        XCTAssertEqual(defaults.lastPlayedSound.id, b.id)
        defaults.customSounds = [a]
        XCTAssertEqual(defaults.lastPlayedSound.id, a.id)
    }
}
