# 달빛 (Dalbit) - 프로젝트 컨텍스트

> 앱 표시 이름: **달빛 / Dalbit** (구 RelaxOn). 루트 디렉토리·프로젝트·스킴·소스 폴더·타깃 모두 `Dalbit`으로 리네임 완료(2026-06-22). **번들ID(`com.leeo.LullabyRecipe`)만 유지.** 루트 경로: `Dalbit/`, Xcode 프로젝트: `Dalbit.xcodeproj`, 소스 폴더: `Dalbit/`, 스킴: `Dalbit`. GitHub 저장소도 `M1zz/Dalbit`으로 리네임 완료(2026-07-14) — Pages URL은 `https://m1zz.github.io/Dalbit/` (구 `/RelaxOn/` 경로는 404).

## 📱 프로젝트 개요

**달빛(Dalbit)**은 여러 개의 자연 소리를 레이어처럼 겹쳐 나만의 완벽한 백색소음 사운드를 만들 수 있는 iOS 앱입니다.

> **한 줄 컨셉 (사용자, 2026-12-21)**: 내가 들어 보고 나에게 맞는 소리를 **최대한 간편하게 찾고, 저장해서, 쉽게 꺼내 쓰는** 앱.
> 기능을 더하거나 고칠 때 이 세 가지(찾기 · 저장 · 꺼내 쓰기)가 쉬워지는지를 먼저 본다.
> 유료는 "너무 좋아서 계속 쓰다가" 만나게 한다 — 무료 한도는 내가 만든 소리 10개(3 → 10, 2026-12-21. 다시 조이지 않는다).

### 🎯 타겟 사용자

**나만의 백색소음을 찾느라 많은 시간과 노력을 소비하는 사람들**

기존에는 YouTube나 여러 앱에서 백색소음을 찾기 위해:
- 수십 개의 영상/사운드를 일일이 들어보고
- 마음에 드는 조합을 찾기 위해 시간을 낭비하고
- 원하는 조합을 찾아도 매번 같은 과정을 반복해야 했습니다

**달빛은 이런 문제를 해결합니다:**
- 원하는 소리들을 직접 선택하고 조합
- 볼륨, 피치 등 세밀한 조정 가능
- 한 번 만든 조합을 저장하여 언제든 재사용
- 수면, 집중, 명상 등 다양한 상황에 최적화된 나만의 사운드

### 핵심 가치
- 🎵 **멀티 레이어 사운드**: 여러 소리를 동시에 재생하여 개인화된 사운드 제작
- 🔥 **캠프파이어 경험**: 따뜻한 캠프파이어 비주얼과 함께하는 편안한 휴식
- 🎹 **배경 음악**: 피아노, 기타 등 배경 음악을 더해 풍부한 사운드 경험
- ⏱️ **수면 타이머**: 설정한 시간 후 자동으로 음악이 멈추는 타이머
- 💾 **저장 및 재사용**: 만든 사운드 조합을 저장하여 즉시 재생

## 🏗️ 아키텍처

### 기술 스택
- **언어**: Swift
- **UI 프레임워크**: SwiftUI
- **오디오**: AVFoundation (AVAudioEngine)
- **아키텍처**: MVVM 패턴
- **최소 지원**: iOS 26.0+

### 주요 디자인 패턴
- MVVM (Model-View-ViewModel)
- ObservableObject & Published 프로퍼티
- Environment Objects for 전역 상태 관리
- SwiftUI Navigation (NavigationStack & navigationDestination)

## 📂 프로젝트 구조

**기능별(feature-first) 배치.** 한 화면을 고칠 때 그 화면의 View·ViewModel·서비스가
한 폴더에 모여 있도록 한다. 계층별(Views/Managers/Models) 배치는 2026-08-16 에 걷어냈다 —
화면 하나 손보려고 네 폴더를 오가야 했다.

```
Dalbit/App/
├── Bootstrap/          # 앱 진입점 (DalbitApp, DalbitSpec, AppDelegate, SceneDelegate, MainTabView)
│
├── DesignSystem/       # Theme(색·타이포·간격) · Components(버튼·카드·유리) · CosmicBackground(별·혜성)
│
├── Core/               # 기능에 종속되지 않는 토대
│   ├── Audio/          # AudioEngineManager(단일 재생) · AudioLayerManager(레이어) · BackgroundSound
│   ├── Models/         # CustomSound · AudioVariation · PresetSound · OriginalSound · AlarmItem
│   ├── Storage/        # UserDefaultsManager · UserFileManager · Foundation 확장들
│   └── Utils/          # Enums · Common · Haptics
│
├── Features/
│   ├── Player/         # 홈(달) — ListenListView · MoonView · SavedSoundsListView · 재생 ViewModel
│   ├── Studio/         # 소리 만들기 · 고치기 — SoundStudioView 하나 (옛 SoundSaveView · SoundDetailView 는 2026-12-21 에 지움)
│   ├── Timer/          # 수면 타이머 — TimerView · TimePickerView · TimerManager
│   ├── Alarm/          # 알람 — AlarmListView · AlarmEditView · AlarmService
│   ├── Subscription/   # 결제 — SubscriptionView · SubscriptionManager
│   ├── Onboarding/     # 첫 실행 안내(OnboardingView) · 달빛 이야기(AboutDalbitView)
│   ├── Settings/       # 설정 · 나의 기록 · 피드백(LeeoKit 래퍼)
│   ├── Insights/       # 개발자 대시보드 — 사용 통계 · 안정성 · 수집(UsageReportingService)
│   └── Mac/            # 맥 전용 — 메뉴 막대(MacMenuBarView) · 큰 창(MacMainWindow)
│
├── Resources/          # Localizable.xcstrings · LocalizationKeys
└── Assets/             # 이미지 · 오디오(mp3)
```

### 맥 (같은 타깃 · 같은 번들 ID)

`Dalbit` 타깃 하나가 아이폰 · 아이패드 · 맥을 같이 낸다(`SUPPORTED_PLATFORMS` 에 macosx). 구독이 같은 레코드로 이어진다.
- 맥은 메뉴 막대가 주인공이다(`MenuBarExtra`). 큰 창은 소리 만들기(`SoundStudioView` 를 그대로 씀) · 정리 · 요금제용.
- 재생 · 저장 · 구독은 아이폰과 같은 코드다. 맥에 없는 것(오디오 세션 · 햅틱 · UIColor)은 `#if os(iOS)` / `canImport(UIKit)` 로 감쌌다.
- 아이폰 화면 파일은 맥 빌드에서 뺀다 — 빌드 설정 `EXCLUDED_SOURCE_FILE_NAMES[sdk=macosx*]` 목록.
  **아이폰 전용 화면 파일을 새로 만들면 이 목록에 더한다.** 맥 빌드가 깨지면 먼저 이걸 본다.
- 맥 음량은 `AudioEngineManager.masterVolume`(아이폰은 늘 1).

### 앱 클립 — 친구에게 권하기 (`DalbitClip` 타깃, 2026-12-22)

- 링크 하나(`ClipInvite.url`, Apple 기본 앱 클립 주소)로 앱 없이 열린다. 앱이 깔려 있으면 앱이 그 소리를 튼다.
- 앱 클립은 용량 때문에 작은 소리 8개(`ClipInvite.kit`)만 담는다 — 눌러 겹쳐 보는 맛보기. 소리를 더하려면 `kit` 과 타깃의 리소스를 같이 고친다.
- 보낸 사람의 소리는 링크에 담겨 앱 그룹으로 넘어가고, 앱을 받아 처음 열면 그대로 나온다(`ClipInvite.takeFromClip`).
- 앱 클립 연결 권한은 맥에 없어서 맥은 `Dalbit/Dalbit-mac.entitlements` 를 쓴다. 권한을 더할 때는 두 파일을 같이 본다.

### 어디에 둘지 고를 때

- 화면 하나에서만 쓰는 것 → 그 `Features/<기능>/` 안에. **미리 공용으로 빼지 말 것.**
- 두 기능 이상이 쓰면 → `Core/` 또는 `DesignSystem/`.
- 개발자만 보는 화면은 `Features/Insights/` 에 모은다. 사용자 화면과 섞지 않는다
  (공용 조각도 `InsightComponents.swift` 로 따로 둔다).

## 🎵 핵심 기능

### 1. 멀티 레이어 오디오 시스템

**AudioEngineManager** (싱글톤)
- AVAudioEngine 기반 오디오 재생
- 피치, 볼륨, 간격 등 실시간 파라미터 조정
- 페이드 인/아웃 효과

**AudioLayerManager** (최적화)
- 여러 소리를 동시에 재생
- 파일을 메모리에 통째로 풀지 않고 디스크에서 흘려 읽는다 (PCM 버퍼 보관 금지 — 전부 풀면 3.8GB, 2026-11-21 메모리 종료의 원인)
- 백그라운드 스레드 스케줄링으로 CPU 50% 절감
- 3D 공간 오디오 (AVAudioEnvironmentNode)

```swift
// 레이어 추가 예시
let layerId = try audioLayerManager.addLayer(
    filter: .WaterDrop,
    category: .WaterDrop,
    variation: AudioVariation(),
    position: AVAudio3DPoint(x: 0, y: 0, z: 0)
)
audioLayerManager.startAllLayers()
```

### 2. 사운드 제작 워크플로우

```
1. SoundStudioView - 사운드 선택
   ↓
2. 원본 사운드 선택 (여러 개 토글 가능)
   ↓
3. 배경 음악 선택 (선택 사항)
   ↓
4. 볼륨 조절
   ↓
5. 저장 → CustomSound 생성
```

**주요 특징:**
- 토글 방식 선택/해제
- 실시간 미리듣기
- FlowLayout으로 선택된 레이어 표시

**쉽게 만들기** (2026-12-22): 맨 위 "한 번에 만들기"(`StudioMood`) 가 분위기 하나로 배경과 소리를 한 번에 놓는다.
저장할 때 이름은 지어 준다. 저장하지 않고 나가도 다음에 열면 이어진다(`studio.draft`).

**만들기와 고치기는 같은 화면이다** (`SoundStudioView(source:)`, 2026-12-21).
- 내가 만든 소리를 고치면 그 소리를 덮어쓴다(`CustomSoundViewModel.replace` — id · 즐겨찾기 · 재생 기록 유지).
- 기본 소리를 고치면 그것에서 출발해 새 소리로 저장한다(무료 한도를 따른다).
- 보관함 순서는 `CustomSoundViewModel.librarySections` 한 곳: 즐겨찾기 → 내가 만든 소리 → 최근 들은 기본 소리 → 나머지(분류별).
- 앱은 마지막에 듣던 소리로 시작한다(`play(with:)` 가 `lastSound` 를 남긴다).

### 3. 수면 타이머

**TimerView** (새 디자인)
- 시간 선택 휠 (시간/분)
- 원형 프로그레스 바
- 종료 10초 전 페이드 아웃 시작
- 타이머 종료 시 음악 자동 정지

**미니 플레이어 통합:**
- 타이머 활성화 시 남은 시간 표시
- 헤더에 타이머 상태 아이콘

### 4. 캠프파이어 비주얼

**CampfireView**
- 5개 레이어 불꽃 애니메이션
- 재생 상태에 따른 동적 변화
- 불꽃 파편 효과
- 입체적인 장작 디자인

## 🔑 핵심 컴포넌트

### CustomSoundViewModel

메인 ViewModel로 앱의 모든 사운드 상태를 관리합니다.

```swift
class CustomSoundViewModel: ObservableObject {
    @Published var customSounds: [CustomSound] = []
    @Published var selectedSound: CustomSound?
    @Published var isPlaying: Bool = false

    // 주요 메서드
    func play(with sound: CustomSound)
    func stopSound()
    func loadSound()
}
```

### CustomSound 모델

```swift
struct CustomSound: Identifiable, Codable {
    let id: String
    let title: String
    let category: SoundCategory
    let variation: AudioVariation
    let filter: AudioFilter
    let color: String

    // 배경 음악
    let backgroundSound: String?
    let backgroundVolume: Float?

    // 멀티 레이어
    let soundLayers: [SoundLayer]?

    var isLayeredSound: Bool {
        soundLayers != nil && soundLayers!.count > 1
    }
}
```

### AudioVariation

오디오 파라미터를 정의합니다.

```swift
struct AudioVariation: Codable {
    var volume: Float = 1.0          // 0.0 ~ 1.0
    var pitch: Float = 0.0           // -2400 ~ 2400 (cents)
    var interval: Float = 1.5        // 재생 간격 (초)
    var intervalVariation: Float = 0.2
    var volumeVariation: Float = 0.1
    var pitchVariation: Float = 0.0
}
```

## 🎨 UI/UX 가이드라인

### 색상 시스템

```swift
// 주요 색상
Color(.PrimaryPurple)      // 메인 보라색
Color(.DefaultBackground)  // 다크 배경
Color(.TitleText)          // 제목 텍스트
Color(.Text)               // 일반 텍스트

// 다크 그라데이션 배경
LinearGradient(
    gradient: Gradient(colors: [
        Color(red: 0.1, green: 0.05, blue: 0.15),
        Color(red: 0.15, green: 0.1, blue: 0.2),
        Color(red: 0.2, green: 0.15, blue: 0.25)
    ]),
    startPoint: .top,
    endPoint: .bottom
)
```

### 디자인 원칙

1. **일관된 여백**: 20pt ~ 24pt 표준 패딩
2. **카드 디자인**: 흰색 배경, 16pt 코너, 부드러운 그림자
3. **그라데이션 버튼**: PrimaryPurple 그라데이션 + 그림자
4. **다크 테마**: 모든 화면에 다크 그라데이션 배경

### 네비게이션 구조

**전면 리팩토링 완료 (2025-01-17)**
- ❌ Sheet 사용 금지
- ✅ NavigationStack + navigationDestination만 사용
- 모든 화면 전환이 일관된 네이티브 네비게이션

## 📋 최근 주요 변경사항 (2025-01-17)

### 1. 오디오 레이어 최적화
- **AudioLayerManager.swift** 신규 추가
- 버퍼 캐싱으로 메모리 70% 절감
- 백그라운드 스레드 스케줄링으로 CPU 50% 절감
- 10개 이상의 레이어 동시 재생 가능

### 2. 네비게이션 전면 리팩토링
- 7개 모달 → navigationDestination 전환
- NavigationStack 중첩 제거
- presentationDetents 제거
- 일관된 네비게이션 경험

### 3. 타이머 기능 개선
- 독립적인 TimerView 추가
- 헤더에 타이머 상태 표시
- 미니 플레이어에 남은 시간 표시
- 타이머 종료 시 음악 자동 정지
- 페이드 인/아웃 효과

### 4. UI/UX 개선
- 사운드 제작 화면 전면 재설계 (현재는 SoundStudioView)
- 섹션별 카드 레이아웃
- FlowLayout으로 레이어 칩 표시
- 사운드 선택 토글 기능
- 일관된 여백 및 스타일링

### 5. 온보딩 리뉴얼
- 앱 컨셉에 맞는 문구 업데이트
- 다크 그라데이션 배경
- 향상된 페이지 인디케이터
- TutorialView 제거 (즉시 시작)

## 🐛 알려진 이슈

### 경고 메시지
- `onChange(of:perform:)` deprecated (iOS 17+)
  - 영향: 없음 (동작은 정상)
  - 해결: iOS 17+ 전용으로 마이그레이션 필요

### 잠재적 개선사항
- `AudioEngineManager` 가 여전히 1,100줄대다. MARK 로 구획은 나뉘어 있으나,
  Setup/Play/Fade/Buffer 를 파일로 쪼갤 여지가 있다(오디오 코어라 조심스럽게).

## 🔧 개발 가이드

### 새로운 사운드 추가

1. **오디오 파일 준비**
   - 형식: MP3
   - 경로: `Dalbit/App/Assets/Sound/`

2. **Enum 추가**
```swift
// AudioFilter enum에 추가
enum AudioFilter: String, Codable {
    case NewSound = "new_sound"
}

// SoundCategory enum에 추가
enum SoundCategory: String, Codable {
    case NewCategory = "새 카테고리"
}
```

3. **AvailableSound 리스트에 추가**
```swift
// CreateSoundViewModel.loadAvailableSounds()
AvailableSound(
    id: "newsound",
    name: "새 사운드",
    icon: "waveform",
    color: .blue,
    category: .NewCategory,
    filter: .NewSound,
    duration: 2.0
)
```

### 새로운 배경 음악 추가

1. **파일 추가**: `Dalbit/App/Assets/Sound/music/`
2. **BackgroundSound enum 수정**
```swift
enum BackgroundSound: String, CaseIterable {
    case newMusic = "새 음악"

    var fileName: String {
        switch self {
        case .newMusic: return "new_music_10min"
        }
    }

    var colors: [Color] {
        switch self {
        case .newMusic: return [.blue, .purple]
        }
    }
}
```

### 빌드 및 실행

```bash
# 클린 빌드
xcodebuild clean build \
  -project Dalbit.xcodeproj \
  -scheme Dalbit \
  -sdk iphonesimulator \
  -configuration Debug

# 시뮬레이터에서 실행
open -a Simulator
xcodebuild build \
  -project Dalbit.xcodeproj \
  -scheme Dalbit \
  -destination 'platform=iOS Simulator,name=iPhone 15'
```

## 📝 코딩 컨벤션

### Swift 스타일
- 들여쓰기: 4 spaces
- 네이밍: camelCase (변수/함수), PascalCase (타입)
- 한글 주석 사용 (한국어 프로젝트)

### SwiftUI 컴포넌트
```swift
// ViewBuilder 사용
@ViewBuilder
private func componentView() -> some View {
    VStack { ... }
}

// 섹션별 MARK 주석
// MARK: - Body
// MARK: - Helper Views
// MARK: - Actions
```

### 파일 구조
```swift
// 1. Import
import SwiftUI

// 2. Main View/Class
struct MyView: View {
    // 3. Properties (@State, @Binding, etc)
    @State private var value = 0

    // 4. Body
    var body: some View { }

    // 5. Helper Views (private)
    @ViewBuilder
    private func helperView() -> some View { }

    // 6. Actions (private)
    private func action() { }
}

// 7. Preview
struct MyView_Previews: PreviewProvider { }
```

## 🎯 향후 계획

### 단기 목표
- [ ] onChange deprecated 경고 해결
- [x] 첫 실행 안내와 「달빛 이야기」 복원 (2026-08-16)
- [x] 레거시 화면 정리 — 구 타이머·구 사운드 목록·구 제작 화면 삭제 (2026-08-16)
- [x] 기능별 폴더 재편 (2026-08-16)

### 중기 목표
- [ ] 사운드 믹스 저장/불러오기 개선
- [ ] 즐겨찾기 기능
- [ ] 사운드 공유 기능

### 장기 목표
- [ ] iCloud 동기화
- [ ] Widget 지원
- [ ] Apple Watch 앱
- [ ] 커뮤니티 사운드 공유

## 🤝 기여 가이드

### Pull Request
1. 기능별 브랜치 생성
2. 명확한 커밋 메시지 (한글)
3. 빌드 성공 확인
4. 테스트 시나리오 작성

### 커밋 메시지 예시
```
add: 새로운 사운드 필터 추가
fix: 타이머 종료 시 음악 정지 버그 수정
update: 온보딩 화면 디자인 개선
refactor: 네비게이션 구조 전면 리팩토링
```

## 📚 참고 자료

### Apple 문서
- [AVAudioEngine](https://developer.apple.com/documentation/avfaudio/avaudioengine)
- [SwiftUI Navigation](https://developer.apple.com/documentation/swiftui/navigationstack)

### 프로젝트 문서
- [AudioLayerManager 설계](Dalbit/App/Core/Audio/AudioLayerManager.swift)
- [CustomSound 모델](Dalbit/App/Core/Models/CustomSound.swift)
- [사용 통계 수집·조회](docs/USAGE_STATS_HUB.md)
- [4.1.0 릴리즈 노트](docs/RELEASE_NOTES_4.1.0.md)

---

**Last Updated**: 2026-08-16
**Current Version**: 4.1.0
**Maintained by**: 달빛(Dalbit) Team
