//
//  DalbitClipApp.swift
//  DalbitClip
//
//  친구가 보낸 링크를 누르면 앱 없이 열린다. 소리 몇 개를 눌러 겹쳐 보는 것 — 달빛이 하는 일의 맛보기다.
//  친구의 소리는 담아 두었다가 앱을 받으면 그대로 나온다 (→ ClipInvite.swift).
//

import AVFoundation
import StoreKit
import SwiftUI

@main
struct DalbitClipApp: App {
    @StateObject private var player = ClipPlayer()

    var body: some Scene {
        WindowGroup {
            ClipView(player: player)
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { open($0.webpageURL) }
                .onOpenURL { open($0) }
                .preferredColorScheme(.dark)
        }
    }

    private func open(_ url: URL?) {
        guard let invite = ClipInvite(url: url) else { return }
        invite.keepForApp()
        // 친구의 소리 중 여기 담긴 것을 먼저 틀어 둔다 — 열자마자 들린다.
        for name in invite.layers where ClipInvite.kit.contains(name) { player.start(name) }
    }
}

struct ClipView: View {
    @ObservedObject var player: ClipPlayer
    @State private var showsStore = false

    private static let symbols = [
        "Rain.RainMaker": "cloud.rain.fill", "Ambient.Underwater": "water.waves",
        "Bird.Owl": "moon.stars.fill", "Bird.Bird": "bird.fill",
        "WaterDrop.WaterDrop": "drop.fill", "WaterDrop.Cave": "mountain.2.fill",
        "SingingBowl.SingingBowl": "circle.circle", "SingingBowl.TibetanBowl": "bell.fill",
    ]
    private static let accent = Color(red: 0.62, green: 0.56, blue: 0.96)

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                VStack(spacing: 10) {
                    Text("clip.title").font(.title.bold())
                    Text("clip.subtitle").foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .padding(.top, 32)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                    ForEach(ClipInvite.kit, id: \.self) { name in chip(name) }
                }

                Text("clip.note").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: 520)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .background(LinearGradient(colors: [Color(red: 0.06, green: 0.04, blue: 0.13), Color(red: 0.14, green: 0.10, blue: 0.24)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .safeAreaInset(edge: .bottom) {
            Button { showsStore = true } label: {
                Label("clip.get", systemImage: "arrow.down.circle.fill").fontWeight(.semibold).frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(Self.accent)
            .frame(maxWidth: 520)
            .padding(24)
        }
        .appStoreOverlay(isPresented: $showsStore) { SKOverlay.AppClipConfiguration(position: .bottom) }
    }

    private func chip(_ name: String) -> some View {
        let isOn = player.on.contains(name)
        return Button { player.toggle(name) } label: {
            VStack(spacing: 10) {
                Image(systemName: Self.symbols[name] ?? "waveform").font(.title2)
                Text(LocalizedStringKey("sound." + name)).font(.subheadline.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 92)
            .foregroundStyle(isOn ? Color.white : Color.white.opacity(0.75))
            .background(isOn ? Self.accent.opacity(0.55) : Color.white.opacity(0.08), in: .rect(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.white.opacity(isOn ? 0.5 : 0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 작은 소리 몇 개를 겹쳐 튼다. 바탕 소리는 이어서, 나머지는 몇 초씩 쉬었다가 다시 난다.
@MainActor
final class ClipPlayer: ObservableObject {
    @Published private(set) var on: Set<String> = []
    private let engine = AVAudioEngine()
    private var nodes: [String: AVAudioPlayerNode] = [:]
    private var buffers: [String: AVAudioPCMBuffer] = [:]

    func toggle(_ name: String) {
        if on.contains(name) { stop(name) } else { start(name) }
    }

    func start(_ name: String) {
        guard nodes[name] == nil, let buffer = buffer(name) else { return }
        let node = AVAudioPlayerNode()
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
        if !engine.isRunning {
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            try? AVAudioSession.sharedInstance().setActive(true)
            guard (try? engine.start()) != nil else { engine.detach(node); return }
        }
        node.volume = ClipInvite.beds.contains(name) ? 0.6 : 0.9
        nodes[name] = node
        on.insert(name)
        schedule(name)
        node.play()
    }

    func stop(_ name: String) {
        guard let node = nodes.removeValue(forKey: name) else { return }
        on.remove(name)
        node.stop()
        engine.detach(node)
    }

    private func schedule(_ name: String) {
        guard let node = nodes[name], let buffer = buffers[name] else { return }
        let id = ObjectIdentifier(node)
        let rest = ClipInvite.beds.contains(name) ? 0 : Double.random(in: 2...5)
        node.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(rest))
                // 그사이 껐다면(또는 껐다 다시 켰다면) 이 줄기는 여기서 끝난다.
                guard let self, let current = self.nodes[name], ObjectIdentifier(current) == id else { return }
                self.schedule(name)
            }
        }
    }

    private func buffer(_ name: String) -> AVAudioPCMBuffer? {
        if let ready = buffers[name] { return ready }
        guard let file = name.split(separator: ".").last.map(String.init),
              let url = Bundle.main.url(forResource: file, withExtension: "mp3"),
              let audio = try? AVAudioFile(forReading: url),
              let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: AVAudioFrameCount(audio.length)),
              (try? audio.read(into: buffer)) != nil else { return nil }
        buffers[name] = buffer
        return buffer
    }
}
