//
//  TimerView.swift
//  Dalbit
//
//  수면 타이머 — 달에서 위로 스와이프하면 나오는 화면. 시간 선택과 진행 표시.
//

import SwiftUI

struct TimerView: View {
    @EnvironmentObject var viewModel: CustomSoundViewModel
    @ObservedObject var timerManager: TimerManager
    @Binding var isShowingTimer: Bool
    @State private var hours: [Int] = Array(0...23)
    @State private var minutes: [Int] = Array(0...59)
    @State private var isTimerRunning = false

    var body: some View {
        ZStack {
            // 배경 없음(투명) — 상위의 공유 우주 별 배경(Starfield·CosmicEvents)이 비치도록 한다.
            VStack(spacing: 0) {
                if isTimerRunning {
                    // 타이머 실행 중
                    timerProgressView()
                } else {
                    // 타이머 설정 — 큰 글씨에서 화면을 넘으면 스크롤된다(시작 버튼이 밀려나지 않게).
                    ViewThatFits(in: .vertical) {
                        timerSettingView()
                        ScrollView { timerSettingView() }
                    }
                }
            }
            .dsConstrainedWidth()
        }
        // 제목을 달지 않는다 — 홈과 한 NavigationStack 에 있어, 달면 설정 · 소리 만들기의 뒤로 버튼 이름이 된다.
        .onAppear {
            isTimerRunning = timerManager.textTimer != nil && timerManager.remainingSeconds > 0
        }
    }

    // 남은 시간을 VoiceOver용 문자열로 변환
    /// 언어마다 자연스러운 길이 표기("1시간 5분", "1 hour, 5 minutes", "1時間5分")를 시스템 포맷터에 맡긴다.
    /// 고른 시간이 달을 얼마나 채우는가 — 8시간이 보름달. 아주 짧아도 실낱 같은 초승달은 남긴다.
    private var selectedFullness: Double {
        let minutes = timerManager.selectedTimeIndexHours * 60 + timerManager.selectedTimeIndexMinutes
        return min(max(Double(minutes) / 480, 0.06), 1)
    }

    private func formatRemainingTime(_ seconds: Int) -> String {
        let allowed: Set<Duration.UnitsFormatStyle.Unit> = seconds >= 3600 ? [.hours, .minutes] : [.minutes, .seconds]
        return Duration.seconds(max(seconds, 0)).formatted(.units(allowed: allowed, width: .wide))
    }

    // MARK: - Timer Setting View
    @ViewBuilder
    private func timerSettingView() -> some View {
        VStack(spacing: DS.Spacing.xxl) {
            Spacer()

            // 고른 시간만큼 찬 달 — 휠을 돌리면 달이 차고 기운다(8시간이면 보름달).
            // 장식이 아니라 "얼마나 오래" 를 보여 주는 그림이다.
            MoonPhaseGlyph(fullness: selectedFullness, size: 132)

            Spacer()

            // 시간 선택
            TimePickerView(
                hours: $hours,
                minutes: $minutes,
                selectedTimeIndexHours: $timerManager.selectedTimeIndexHours,
                selectedTimeIndexMinutes: $timerManager.selectedTimeIndexMinutes
            )

            Spacer()

            // 시작 버튼
            Button {
                if let sound = viewModel.selectedSound {
                    viewModel.play(with: sound)
                }
                timerManager.startTimer(timerManager: timerManager)
                withAnimation {
                    isTimerRunning = true
                }
            } label: {
                HStack(spacing: DS.Spacing.xs) {
                    Image(systemName: "play.fill")
                    Text(L.Timer.startTimer.localized)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, DS.Spacing.xxl)
            .padding(.bottom, DS.Spacing.xxl)
        }
    }

    // MARK: - Timer Progress View
    @ViewBuilder
    private func timerProgressView() -> some View {
        VStack(spacing: 40) {
            Spacer()

            // 달이 곧 진행 표시다 — 시작할 때의 달에서 시간이 갈수록 기울어, 다 기울면 소리가 멎는다.
            VStack(spacing: DS.Spacing.xl) {
                MoonPhaseGlyph(fullness: selectedFullness * timerManager.progress, size: 200)

                VStack(spacing: DS.Spacing.xs) {
                    timerManager.getTimeText()
                        .foregroundColor(DS.Colors.textPrimary)

                    Text(L.Timer.remainingTime.localized)
                        .font(DS.Font.callout())
                        .foregroundColor(DS.Colors.textSecondary)
                }
                // 남은 시간을 하나의 요소로 묶고, 값이 바뀔 때마다 VoiceOver가 갱신
                .accessibilityElement(children: .combine)
                .accessibilityLabel(L.A11y.remainingTimeLabel.localized)
                .accessibilityValue(formatRemainingTime(timerManager.remainingSeconds))
                .accessibilityAddTraits(.updatesFrequently)
            }

            Spacer()

            // 컨트롤 버튼들
            HStack(spacing: 20) {
                // 중지 버튼
                Button(action: {
                    timerManager.stopTimer(timerManager: timerManager)
                    withAnimation {
                        isTimerRunning = false
                    }
                }) {
                    VStack(spacing: DS.Spacing.xs) {
                        ZStack {
                            Circle()
                                .fill(DS.Colors.surfaceSunken)
                                .frame(width: 70, height: 70)

                            Image(systemName: "stop.fill")
                                .font(.system(size: 24))
                                .foregroundColor(DS.Colors.textSecondary)
                        }

                        Text(L.Timer.stop.localized)
                            .font(DS.Font.caption())
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(L.Timer.stop.localized)

                Spacer()

                // 일시정지/재개 버튼
                Button(action: {
                    if let timer = timerManager.textTimer, timer.isValid {
                        timerManager.pauseTimer(timerManager: timerManager)
                    } else {
                        timerManager.resumeTimer(timerManager: timerManager)
                        if let sound = viewModel.selectedSound {
                            viewModel.play(with: sound)
                        }
                    }
                }) {
                    VStack(spacing: DS.Spacing.xs) {
                        ZStack {
                            Circle()
                                .fill(DS.Colors.accentFillBottom)
                                .frame(width: 90, height: 90)
                                .shadow(color: DS.Colors.accent.opacity(0.4), radius: 16, x: 0, y: 8)

                            Image(systemName: timerManager.textTimer?.isValid == true ? "pause.fill" : "play.fill")
                                .font(.system(size: 32))
                                .foregroundColor(.white)
                        }

                        Text(timerManager.textTimer?.isValid == true ? L.Timer.pause.localized : L.Timer.resume.localized)
                            .font(DS.Font.caption())
                            .foregroundColor(DS.Colors.textSecondary)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(timerManager.textTimer?.isValid == true ? L.Timer.pause.localized : L.Timer.resume.localized)
            }
            .padding(.horizontal, 60)
            .padding(.bottom, 60)
        }
    }
}

// MARK: - Moon Phase

/// 찬 정도(0 = 그믐, 0.5 = 반달, 1 = 보름)를 그리는 달. 타이머의 길이와 남은 시간을 보여 준다.
/// 채운 원판을 깔지 않고 빛으로만 그린다 — 어두운 쪽으로 배경의 별이 비친다.
struct MoonPhaseGlyph: View {
    var fullness: Double
    var size: CGFloat = 132

    var body: some View {
        let moon = size * 0.62
        ZStack {
            // 달빛 — 찰수록 밝다.
            Circle()
                .fill(RadialGradient(colors: [DS.Colors.accent.opacity(0.10 + 0.24 * fullness), DS.Colors.accent.opacity(0)],
                                     center: .center, startRadius: 0, endRadius: size * 0.5))
            // 어두운 쪽 — 윤곽만 남겨 달이 어디까지인지 알게 한다.
            Circle()
                .strokeBorder(DS.Colors.accent.opacity(0.22), lineWidth: 1)
                .frame(width: moon, height: moon)
            // 빛나는 쪽
            MoonPhaseShape(fullness: fullness)
                .fill(LinearGradient(colors: [.white, DS.Colors.accent.opacity(0.85)],
                                     startPoint: .topTrailing, endPoint: .bottomLeading))
                .frame(width: moon, height: moon)
                .shadow(color: DS.Colors.accent.opacity(0.5), radius: size * 0.08)
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.6), value: fullness)
        .accessibilityHidden(true)
    }
}

/// 달의 빛나는 부분 — 오른쪽 가장자리 반원과, 찬 정도에 따라 좌우로 움직이는 명암 경계(타원 호).
struct MoonPhaseShape: Shape {
    var fullness: Double

    var animatableData: Double {
        get { fullness }
        set { fullness = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let f = min(max(fullness, 0), 1)
        // 경계의 가로 반지름: 초승달이면 오른쪽(+), 보름에 가까우면 왼쪽(−)으로 불룩하다.
        let w = r * CGFloat(1 - 2 * f)
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        path.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        for step in 0...48 {
            let a = Double.pi / 2 - Double.pi * Double(step) / 48
            path.addLine(to: CGPoint(x: c.x + w * CGFloat(cos(a)), y: c.y + r * CGFloat(sin(a))))
        }
        path.closeSubpath()
        return path
    }
}
