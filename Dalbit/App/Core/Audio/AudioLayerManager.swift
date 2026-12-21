//
//  AudioLayerManager.swift
//  Dalbit
//
//  Created by Claude on 2026/01/16.
//

import AVFoundation
import Combine

/// 오디오 레이어 생명주기 및 성능 최적화를 담당하는 관리자
final class AudioLayerManager {

    // MARK: - Types

    /// 오디오 레이어 정보
    struct AudioLayer {
        let id: UUID
        let player: AVAudioPlayerNode
        let pitchEffect: AVAudioUnitTimePitch
        /// 이 레이어만 쓰는 파일 핸들. 재생기가 여기서 직접 읽어 가므로 레이어끼리 나눠 쓰지 않는다.
        let audioFile: AVAudioFile
        let variation: AudioVariation
        var position: AVAudio3DPoint
        let filter: AudioFilter
        let category: SoundCategory

        // 스케줄링 상태
        var isScheduling: Bool = false
        var lastScheduleTime: Date?
    }

    // MARK: - Properties

    private let engine: AVAudioEngine
    private let environmentNode: AVAudioEnvironmentNode?
    private var isSpatialAudioEnabled: Bool

    /// 현재 활성화된 레이어들
    private(set) var layers: [UUID: AudioLayer] = [:]

    /// 레이어별 스케줄링 타이머
    private var schedulingTimers: [UUID: Timer] = [:]

    /// 레이어 재생 시 호출되는 콜백 (filter, volume, pitch)
    var onLayerPlay: ((AudioFilter, Float, Float) -> Void)?

    // MARK: - Initialization

    init(engine: AVAudioEngine, environmentNode: AVAudioEnvironmentNode?, isSpatialAudioEnabled: Bool) {
        self.engine = engine
        self.environmentNode = environmentNode
        self.isSpatialAudioEnabled = isSpatialAudioEnabled
    }

    // MARK: - Public Methods

    /// 레이어 추가
    func addLayer(
        filter: AudioFilter,
        category: SoundCategory,
        variation: AudioVariation,
        position: AVAudio3DPoint
    ) throws -> UUID {
        let layerId = UUID()

        // 파일은 열기만 한다. 소리는 재생할 때 디스크에서 흘려 읽는다(scheduleNextBuffer).
        //
        // ⚠️ 파일을 PCM 버퍼로 통째로 풀어 보관하지 말 것. 10분짜리 한 개가 약 230MB 이고
        //    앱의 소리를 전부 풀면 3.8GB 다. 예전에는 한 번 튼 소리를 전부 캐시에 쌓아 두어서
        //    소리를 이것저것 들어 보면 메모리 한도(3GB)를 넘어 앱이 죽었다.
        let fileName = filter.rawValue
        guard let fileURL = Bundle.main.url(forResource: fileName, withExtension: "mp3") else {
            throw AudioLayerError.fileNotFound(fileName)
        }
        let audioFile = try AVAudioFile(forReading: fileURL)
        guard audioFile.length > 0 else {
            throw AudioLayerError.bufferCreationFailed
        }

        // 플레이어 및 이펙트 생성
        let player = AVAudioPlayerNode()
        let pitchEffect = AVAudioUnitTimePitch()

        // 엔진에 노드 추가
        engine.attach(player)
        engine.attach(pitchEffect)

        let format = audioFile.processingFormat

        // 공간음향 활성화 여부에 따라 연결
        if isSpatialAudioEnabled, let environment = environmentNode {
            engine.connect(player, to: pitchEffect, format: format)
            engine.connect(pitchEffect, to: environment, format: format)
            // ⚠️ 엔진은 켜질 때 입력이 하나도 없는 환경 노드의 출력을 빼 버린다(배경음만 듣고 있을 때가 그렇다).
            //    그대로 레이어를 틀면 "player started when in a disconnected state" 로 앱이 죽는다 —
            //    배경음만 듣다가 효과음을 둘 이상 겹치는 순간이었다. 출력이 빠져 있으면 다시 잇는다.
            if engine.outputConnectionPoints(for: environment, outputBus: 0).isEmpty {
                engine.connect(environment, to: engine.mainMixerNode, format: nil)
            }
            player.position = position
        } else {
            engine.connect(player, to: pitchEffect, format: format)
            engine.connect(pitchEffect, to: engine.mainMixerNode, format: format)
        }

        // 초기 설정 적용
        player.volume = variation.volume
        pitchEffect.pitch = Float(variation.pitch * 100)

        // 레이어 생성
        let layer = AudioLayer(
            id: layerId,
            player: player,
            pitchEffect: pitchEffect,
            audioFile: audioFile,
            variation: variation,
            position: position,
            filter: filter,
            category: category
        )

        layers[layerId] = layer

        print("✅ [LayerManager] 레이어 추가: \(fileName) (ID: \(layerId))")

        return layerId
    }

    /// 레이어 제거
    func removeLayer(_ layerId: UUID) {
        guard let layer = layers[layerId] else {
            Log.audio.caution("⚠️ [LayerManager] 제거할 레이어를 찾을 수 없음: \(layerId)")
            return
        }

        // 타이머 정리
        schedulingTimers[layerId]?.invalidate()
        schedulingTimers.removeValue(forKey: layerId)

        // 페이드아웃 후 제거
        fadeOutAndRemove(layer: layer)

        // 레이어 목록에서 제거
        layers.removeValue(forKey: layerId)

        print("🗑️ [LayerManager] 레이어 제거: \(layer.filter.rawValue)")
    }

    /// 모든 레이어 제거
    func removeAllLayers() {
        let layerIds = Array(layers.keys)
        for layerId in layerIds {
            removeLayer(layerId)
        }

        print("🗑️ [LayerManager] 모든 레이어 제거 완료")
    }

    /// 레이어 재생 시작
    func startLayer(_ layerId: UUID) {
        guard var layer = layers[layerId] else {
            Log.audio.caution("⚠️ [LayerManager] 재생할 레이어를 찾을 수 없음: \(layerId)")
            return
        }

        layer.isScheduling = true
        layers[layerId] = layer

        scheduleNextBuffer(for: layerId)

        if !layer.player.isPlaying {
            layer.player.play()
        }

        print("▶️ [LayerManager] 레이어 재생 시작: \(layer.filter.rawValue)")
    }

    /// 모든 레이어 재생 시작
    func startAllLayers() {
        for layerId in layers.keys {
            startLayer(layerId)
        }
    }

    /// 엔진 구성 변경(백그라운드 전환·라우트 변경) 후 활성 레이어를 다시 스케줄해 재생을 이어간다.
    /// 엔진이 정지하면 플레이어의 예약 버퍼가 사라지므로 재스케줄이 필요하다.
    func rescheduleActiveLayers() {
        for (layerId, layer) in layers where layer.isScheduling {
            scheduleNextBuffer(for: layerId)
            if !layer.player.isPlaying {
                layer.player.play()
            }
        }
    }

    /// 레이어 볼륨 변경
    func setLayerVolume(_ layerId: UUID, volume: Float) {
        guard let layer = layers[layerId] else { return }
        layer.player.volume = max(0.0, min(1.0, volume))
    }

    /// 레이어 피치 변경
    func setLayerPitch(_ layerId: UUID, pitch: Float) {
        guard let layer = layers[layerId] else { return }
        layer.pitchEffect.pitch = Float(pitch * 100)
    }

    /// 레이어 위치 변경
    func setLayerPosition(_ layerId: UUID, position: AVAudio3DPoint) {
        guard var layer = layers[layerId] else { return }
        layer.position = position
        layer.player.position = position
        layers[layerId] = layer
    }

    /// 레이어 위치 가져오기
    func getLayerPosition(_ layerId: UUID) -> AVAudio3DPoint? {
        return layers[layerId]?.position
    }

    /// 공간음향 설정 변경
    func setSpatialAudioEnabled(_ enabled: Bool) {
        isSpatialAudioEnabled = enabled
        // 모든 레이어를 재연결해야 하므로 재시작 필요
        print("🎧 [LayerManager] 공간음향 설정 변경: \(enabled)")
    }

    /// 현재 레이어 정보 가져오기
    func getLayerInfo(_ layerId: UUID) -> (filter: AudioFilter, category: SoundCategory, variation: AudioVariation)? {
        guard let layer = layers[layerId] else { return nil }
        return (layer.filter, layer.category, layer.variation)
    }

    /// 모든 레이어 ID 가져오기
    func getAllLayerIds() -> [UUID] {
        return Array(layers.keys)
    }

    // MARK: - Private Methods

    /// 다음 버퍼 스케줄링
    private func scheduleNextBuffer(for layerId: UUID) {
        guard var layer = layers[layerId], layer.isScheduling else { return }

        let randomizedInterval = layer.variation.randomizedInterval
        let randomVolume = layer.variation.randomizedVolume
        let randomPitch = getRandomizedPitch(for: layer.variation)

        // 파일 한 바퀴를 건다 — 메모리에 올리지 않고 디스크에서 흘려 읽는다
        layer.player.scheduleFile(layer.audioFile, at: nil) { [weak self] in
            guard let self = self else { return }

            // 다음 차례는 반드시 메인에서 잇는다.
            //
            // ⚠️ 백그라운드 큐로 돌리지 말 것. `layers` 는 메인에서 레이어를 더하고 빼는 사전인데,
            //    예전에는 이 줄이 global 큐에서 같은 사전을 고쳐 썼다. 소리를 바꾸는 순간 두 스레드가
            //    한 사전을 동시에 고치면 앱이 그대로 죽는다. 파일을 거는 일은 가벼워서 메인이면 충분하다.
            DispatchQueue.main.asyncAfter(deadline: .now() + randomizedInterval) {
                self.scheduleNextBuffer(for: layerId)
            }
        }

        // 플레이어 시작
        if !layer.player.isPlaying {
            layer.player.play()
        }

        // 변동폭 적용
        layer.player.volume = randomVolume
        layer.pitchEffect.pitch = randomPitch

        // 재생 이벤트 콜백 (메인 스레드에서 UI 업데이트용)
        onLayerPlay?(layer.filter, randomVolume, randomPitch)

        layer.lastScheduleTime = Date()
        layers[layerId] = layer
    }

    /// 페이드아웃 후 노드 제거
    private func fadeOutAndRemove(layer: AudioLayer) {
        let initialVolume = layer.player.volume
        var fadeStep = 0
        let totalSteps = 20
        let fadeInterval = 0.005 // 0.1초 페이드아웃

        let fadeTimer = Timer.scheduledTimer(withTimeInterval: fadeInterval, repeats: true) { [weak self] timer in
            guard let self = self else {
                timer.invalidate()
                return
            }

            fadeStep += 1
            let newVolume = initialVolume * Float(totalSteps - fadeStep) / Float(totalSteps)
            layer.player.volume = max(0, newVolume)

            if fadeStep >= totalSteps {
                timer.invalidate()

                // 플레이어 중지 및 detach
                layer.player.stop()
                self.engine.detach(layer.player)
                self.engine.detach(layer.pitchEffect)

                print("✅ [LayerManager] 레이어 fadeOut 완료: \(layer.filter.rawValue)")
            }
        }

        RunLoop.current.add(fadeTimer, forMode: .common)
    }



    /// 변동폭이 적용된 피치 계산
    private func getRandomizedPitch(for variation: AudioVariation) -> Float {
        let basePitch = variation.pitch
        let variationAmount = variation.pitchVariation

        if variationAmount > 0 {
            let randomFactor = Float.random(in: -variationAmount...variationAmount)
            let randomizedPitch = basePitch + randomFactor
            return Float(randomizedPitch * 100)
        }

        return Float(basePitch * 100)
    }
}

// MARK: - Errors

enum AudioLayerError: Error {
    case fileNotFound(String)
    case bufferCreationFailed
    case engineNotRunning

    var localizedDescription: String {
        switch self {
        case .fileNotFound(let fileName):
            return "오디오 파일을 찾을 수 없습니다: \(fileName)"
        case .bufferCreationFailed:
            return "오디오 버퍼 생성에 실패했습니다"
        case .engineNotRunning:
            return "오디오 엔진이 실행 중이지 않습니다"
        }
    }
}
