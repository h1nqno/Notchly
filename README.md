<img src="design/icon_1024.png" width="96" alt="Notchly 아이콘">

# Notchly

MacBook 노치를 작은 대시보드로 쓰는 macOS 앱입니다. 마우스를 올리면 노치가 펼쳐지고, 닫혀 있는 동안에는 양옆에 재생 중인 음악이나 타이머, 다운로드 진행률, Claude Code 작업 상태가 짧게 뜹니다.

| | |
|---|---|
| 플랫폼 | macOS 14 이상, Apple Silicon과 Intel 겸용 |
| 언어 | Swift(SwiftUI + AppKit), SMC 읽기만 C |
| 규모 | Swift 약 7,500줄, 외부 라이브러리 없음 |
| 빌드 | XcodeGen, 셸 스크립트로 universal DMG 생성 |

노치가 없는 화면에서는 메뉴 막대 가운데에 가상 노치를 그려 똑같이 동작합니다. 메뉴 막대 아이콘은 두지 않았고, 설정과 종료는 노치 우클릭 메뉴에 있습니다.

## 기능

### 열린 노치

탭이 여섯 개 있고, 탭마다 노치 크기가 다릅니다. 탭을 바꾸면 스프링 애니메이션으로 크기가 바뀝니다. 탭에 표시할 카드와 타일은 설정에서 고릅니다.

| 탭 | 내용 |
|---|---|
| 홈 | CPU, 메모리, 네트워크 업로드와 다운로드, 전력(W), Claude 요금제 사용량(5시간 또는 Fable, 주간) |
| 미디어 | Apple Music과 Spotify 재생 정보와 제어, 캘린더 일정(노치에서 바로 추가), 직접 고른 도시의 날씨 |
| 트레이 | 노치로 끌어다 놓은 파일 보관, 다시 끌어내기, 우클릭으로 이미지·영상·오디오 형식 변환 |
| 클립보드 | 복사한 텍스트와 이미지 기록 |
| 집중 | 여러 개가 동시에 도는 타이머, 알람 소리, 할 일 목록, 맥북을 덮어도 작업을 계속 돌리는 실행 버튼 |
| 단축어 | 고정해 둔 macOS 단축어를 버튼으로 실행 |

### 닫힌 노치

닫힌 노치는 양옆으로 조금 넓어지면서 정보를 보여 줍니다. 종류는 세 가지입니다.

| 종류 | 표시하는 것 |
|---|---|
| 계속 떠 있는 표시 | 재생 중인 음악과 이퀄라이저, 진행 중인 타이머, 다운로드 진행률, Claude Code 작업 상태 |
| 잠깐 뜨는 알림 | 볼륨, 밝기, 충전기 연결, 블루투스 기기 연결과 해제, 타이머 완료, 다운로드 완료 |
| 아래로 펼쳐지는 알림 | AirPods 연결(왼쪽, 오른쪽, 케이스 배터리), Claude Code 작업 완료(프로젝트 이름과 마지막 응답 첫 줄) |

전체 화면 앱이 앞에 오면 노치를 숨깁니다. 테마(검정, 유리)와 모서리 둥글기, 열고 닫는 지연 시간, 로그인 시 자동 실행도 설정에서 바꿀 수 있습니다.

## 구현하면서 풀었던 문제

### 메뉴 막대 클릭을 막지 않는 투명 창

노치 창은 테두리 없는 `NSPanel`이고 메뉴 막대보다 위 레벨에 떠 있습니다. 창 크기는 가장 큰 탭에 맞춰 920×280pt로 고정해 두고, 열리고 닫힐 때는 창 안에서 SwiftUI 도형만 스프링으로 움직입니다.

이렇게 하면 투명한 창이 화면 위쪽을 항상 덮고 있어서, 그대로 두면 메뉴 막대와 그 아래 창을 누를 수 없습니다. 그래서 평소에는 `ignoresMouseEvents`를 켜 두고, 마우스가 지금 그려진 노치 모양 안에 들어왔을 때만 끕니다. 마우스 위치는 전역 이벤트 모니터로 받습니다. 알림 때문에 노치 크기가 바뀌거나 커서가 순간 이동하면 이벤트가 오지 않는데, 이런 경우는 0.25초 타이머가 메웁니다.

열고 닫는 조건도 여기서 정합니다. 파일을 끌고 들어오면 0.05초 만에 트레이 탭으로 열립니다. 텍스트를 입력하는 중이거나 우클릭 메뉴가 떠 있을 때, 트레이에서 파일을 끌어내는 중에는 마우스가 벗어나도 닫지 않습니다.

노치 크기는 `NSScreen`의 `safeAreaInsets`와 `auxiliaryTopLeftArea`, `auxiliaryTopRightArea`로 계산합니다. 노치가 없는 화면이면 폭 190pt짜리 가상 노치를 메뉴 막대 높이에 맞춰 그립니다.

관련 코드: [NotchWindowController.swift](Notchly/Window/NotchWindowController.swift), [NotchPanel.swift](Notchly/Window/NotchPanel.swift), [NotchGeometry.swift](Notchly/Core/NotchGeometry.swift)

### 닫힐 때 남던 잔상

처음에는 탭 내용이 노치와 같은 스프링으로 흐려졌습니다. 그랬더니 노치는 이미 줄었는데 그 안에 그래프가 잠깐 남아 보였습니다. 내용은 노치가 줄어들기 전에 0.09초 만에 먼저 사라지게 바꿨습니다.

원인이 하나 더 있었습니다. 투명 창은 줄어든 영역을 바로 다시 그리지 않아서 이전 픽셀이 남을 때가 있습니다. 닫힘 애니메이션이 끝날 즈음인 0.35초와 0.8초 뒤에 창 전체를 한 번씩 다시 그리게 했습니다.

관련 코드: [NotchRootView.swift](Notchly/Views/NotchRootView.swift)

### 실제 소리에 반응하는 이퀄라이저

노치 옆 막대 네 개는 지금 스피커로 나가는 소리를 분석해서 움직입니다.

macOS 14.2에 들어온 Core Audio 프로세스 탭으로 시스템 출력을 받습니다. 탭을 입력으로 쓰는 비공개 집합 장치(aggregate device)를 만들고, IO 콜백에서 샘플을 읽습니다. 샘플은 1024개씩 Hann 창을 씌워 vDSP로 FFT한 뒤 40Hz부터 12kHz까지를 네 대역으로 나눕니다.

대역 에너지를 그대로 쓰면 볼륨을 줄였을 때 막대가 거의 움직이지 않습니다. 각 대역 값을 그 대역의 최근 최댓값으로 나눠서 볼륨과 상관없이 움직이게 했습니다. 값은 빨리 오르고 천천히 내려오며, 화면에는 초당 30번까지만 보냅니다.

캡처는 음악이 재생 중이고 이퀄라이저가 화면에 보일 때만 돕니다. 권한이 없거나 macOS가 14.2보다 낮으면 장식용 애니메이션으로 대신합니다. 소리는 분석만 하고 저장하거나 전송하지 않습니다.

관련 코드: [AudioSpectrum.swift](Notchly/Features/AudioSpectrum.swift)

### Claude Code와 파일로 주고받기

터미널에서 도는 Claude Code의 상태를 노치에 띄우려면 CLI와 앱이 통신해야 합니다. 소켓이나 로컬 서버는 두지 않고 파일로 처리했습니다. 훅 스크립트가 이벤트마다 JSON 파일 하나를 `~/Library/Application Support/Notchly/events`에 쓰면, 앱이 `DispatchSource`로 폴더를 지켜보다가 읽고 지웁니다.

파일로 주고받을 때 생기는 문제는 이렇게 막았습니다.

- 스크립트는 임시 파일에 다 쓴 뒤 `mv`로 이름을 바꿉니다. 앱이 쓰다 만 파일을 읽을 일이 없습니다.
- 파일 이름에 시각이 들어 있어서 이름순으로 읽으면 시간순이 됩니다.
- 앱이 꺼져 있던 동안 쌓인 이벤트는 띄우지 않고 지웁니다. 2분이 넘은 이벤트도 버립니다.
- 폴더 감시가 이벤트를 놓칠 때를 대비해 5초마다 한 번 더 확인합니다.

"확인 필요" 상태에는 처리가 하나 더 필요했습니다. 권한 확인 창이 뜨면 "확인 필요"로 바꾸고, 사용자가 허용해서 도구가 실행되면 "작업 중"으로 되돌려야 합니다. 그런데 `PostToolUse` 훅은 도구를 호출할 때마다 불립니다. 권한을 요청할 때 세션별 마커 파일을 만들어 두고, `PostToolUse`에서는 마커가 있는 세션만 이벤트를 남기게 했습니다.

훅은 표준 출력에 아무것도 쓰지 않습니다. 출력이 있으면 Claude Code의 권한 결정에 끼어들 수 있어서입니다.

요금제 사용량은 두 곳에서 받아 합칩니다. 하나는 상태 표시줄 스크립트입니다. Claude Code가 상태 표시줄에 넘겨 주는 `rate_limits` 값을 파일로 저장하고, 앱은 10초마다 파일 수정 시각을 확인합니다. 터미널에서 쓰는 동안 바로 갱신되지만 Fable 한도는 들어 있지 않습니다.

다른 하나는 설치된 Claude Code에 직접 묻는 방법입니다. `claude -p`를 띄워 `get_usage` 제어 요청만 보내면 `/usage` 화면과 같은 값이 옵니다. 프롬프트를 보내지 않으니 사용량을 쓰지 않고, 로그인 정보도 Claude Code가 직접 씁니다. 앱을 켤 때, 홈 탭의 타일이 보일 때, 설정의 Claude 화면을 열 때만 조회하고 간격은 5분 이상 둡니다.

상태 표시줄은 리셋이 지난 한도를 빼고 넘기기 때문에, 5시간 값이 없다고 해서 5시간 한도가 없는 요금제라고 볼 수는 없습니다. 요금제에 어떤 한도가 있는지는 조회 응답으로만 판단합니다. 설정에서 고른 한도(5시간 또는 Fable)가 요금제에 없으면 다른 쪽을 대신 보여 줍니다. 마지막 갱신이 1시간을 넘기면 타일에 주황색으로 표시합니다.

연결 버튼은 `~/.claude/settings.json`을 `settings.json.notchly-backup`으로 백업한 뒤 Notchly 항목만 추가합니다. 기존 설정과 다른 훅은 그대로 둡니다. 이미 다른 상태 표시줄을 쓰고 있으면 연결할 때 바뀐다는 걸 먼저 알려 줍니다.

관련 코드: [claude-hook.sh](scripts/claude-hook.sh), [ClaudeEventsWatcher.swift](Notchly/Features/ClaudeEventsWatcher.swift), [ClaudeSessionsStore.swift](Notchly/Features/ClaudeSessionsStore.swift), [ClaudeLimitsStore.swift](Notchly/Features/ClaudeLimitsStore.swift), [ClaudeUsageFetcher.swift](Notchly/Features/ClaudeUsageFetcher.swift), [ClaudeIntegration.swift](Notchly/Onboarding/ClaudeIntegration.swift)

### 시스템 수치 직접 읽기

홈 탭의 수치는 라이브러리 없이 커널과 IOKit API로 읽습니다.

| 값 | 읽는 방법 |
|---|---|
| CPU | `host_statistics`의 CPU 틱 차이 |
| 메모리 | `host_statistics64`. 활성 상태 보기의 "사용된 메모리"와 같은 식(앱 메모리 + 와이어드 + 압축) |
| 네트워크 | `getifaddrs`로 `en*` 인터페이스의 바이트 카운터 차이. 32비트 카운터가 한 바퀴 돌아도 맞게 계산 |
| 전력 | SMC의 `PSTR` 키. 읽을 수 없는 기종에서는 배터리 컨트롤러 값으로 대신 |
| 밝기 | 비공개 프레임워크 DisplayServices를 `dlopen`으로 불러 읽기 |

SMC 코드는 C로 썼고 읽기만 합니다. 쓰기 기능은 넣지 않았습니다. 밝기는 공개 API가 없어서 비공개 프레임워크를 썼는데, 프레임워크를 찾지 못하면 밝기 알림만 꺼지고 나머지는 그대로 동작합니다. 자동 밝기가 천천히 바꾸는 값은 무시하고, 0.2초 사이에 3% 이상 바뀔 때만 알립니다.

관련 코드: [SystemStats.swift](Notchly/Features/SystemStats.swift), [SMC.c](Notchly/Support/SMC.c), [SystemMonitors.swift](Notchly/Features/SystemMonitors.swift)

### 덮어도 계속 실행하기

집중 탭에서 실행을 누르면 맥북을 덮어도 화면만 꺼지고 하던 작업은 계속됩니다. macOS의 공식 잠자기 방지는 덮개를 닫을 때 생기는 잠자기를 막지 못해서 세 가지를 겹쳐 썼습니다.

| 막는 것 | 방법 | 권한 |
|---|---|---|
| 가만히 둘 때의 잠자기 | `ProcessInfo.beginActivity` | 없음 |
| 덮개를 닫을 때의 잠자기 | `IOPMrootDomain`의 `kPMSetClamshellSleepState` | 없음 |
| 모든 잠자기 | `pmset disablesleep` | 관리자 |

두 번째만으로는 부족합니다. macOS의 `powerd`도 같은 값을 쓰면서 상황에 따라 지우는데, 덮인 채로 지워지면 커널이 그 자리에서 맥을 재웁니다. 앱이 다시 켜도 이미 늦습니다. 그래서 처음 실행할 때 관리자 권한을 한 번 받아 세 번째까지 씁니다. 권한은 `/etc/sudoers.d/notchly`에 `pmset -a disablesleep 0`과 `1` 두 명령만 허용하는 규칙으로 남기고, `visudo`로 문법을 검사한 뒤에만 설치합니다. 암호는 macOS가 받고 앱에는 전달되지 않습니다.

평소에 덮으면 화면이 꺼지는 건 맥이 잠들기 때문입니다. 잠자기만 막으면 덮은 채로 화면이 계속 켜져 있어서, `IOPMrootDomain`의 덮개 알림을 받아 `pmset displaysleepnow`로 직접 끕니다. 외부 화면을 쓰는 중에는 끄지 않습니다.

`disablesleep`은 앱이 꺼져도 남는 값이라 되돌리는 길을 여러 개 두었습니다.

- 중지를 누르거나 Notchly를 종료하면 되돌립니다. 배터리로 쓰는 중 20% 이하가 되어도 끕니다.
- 앱이 비정상 종료되면 따로 띄워 둔 셸 프로세스가 5초 안에 되돌립니다.
- 맥이 갑자기 꺼졌다면 다음에 Notchly를 켤 때 되돌립니다. 앱은 항상 꺼진 상태로 시작합니다.

정말 끊기지 않았는지는 자는 동안 멈추는 시계(`CLOCK_UPTIME_RAW`)와 멈추지 않는 시계(`CLOCK_MONOTONIC_RAW`)의 차이로 잽니다. 덮었다가 열면 덮은 시간과 잠든 시간을 노치에 알림으로 보여 줍니다.

관련 코드: [KeepAwakeStore.swift](Notchly/Features/KeepAwakeStore.swift), [SystemSleep.swift](Notchly/Features/SystemSleep.swift)

### 권한은 필요한 만큼만

노치 앱은 시스템 곳곳을 들여다보기 때문에 권한을 많이 요구하기 쉽습니다. 기능마다 권한 없이 되는 방법이 있으면 그쪽을 썼습니다.

- 전체 화면 감지는 `CGWindowList`에서 맨 앞 앱 창의 위치와 크기만 읽습니다. 화면 기록 권한이 필요 없습니다.
- 날씨는 위치 권한을 받지 않고 설정에서 고른 도시로 조회합니다. API 키가 필요 없는 Open-Meteo를 씁니다.
- 다운로드 진행률은 브라우저가 만드는 임시 파일(`.crdownload`, `.part`, `.download`)과 Finder 진행 막대용 확장 속성에서 읽습니다.
- 클립보드는 비밀번호 관리자가 nspasteboard.org 관례로 숨김 표시한 항목을 기록하지 않습니다.

권한을 묻는 순서도 손봤습니다. IOBluetooth는 권한이 정해지지 않은 상태에서 호출하면 메인 스레드를 막고 기다립니다. 권한 요청은 CoreBluetooth로 비동기로 하고, 허용된 뒤에만 기기 감시를 시작합니다. 처음 실행할 때는 초기 설정 창에서 쓰려는 기능의 권한만 하나씩 허용하게 해서 권한 창이 한꺼번에 뜨지 않습니다.

관련 코드: [FullscreenDetector.swift](Notchly/Window/FullscreenDetector.swift), [DownloadsMonitor.swift](Notchly/Features/DownloadsMonitor.swift), [ClipboardStore.swift](Notchly/Features/ClipboardStore.swift), [PermissionsCenter.swift](Notchly/Onboarding/PermissionsCenter.swift)

## 프로젝트 구조

```
Notchly/
├── App/          앱 진입점
├── Core/         상태(AppModel), 설정(AppSettings), 노치 크기
├── Window/       노치 창, 우클릭 메뉴, 설정·초기 설정 창, 전체 화면 감지
├── Views/        노치 화면(탭, 양옆 표시, 설정 화면)
├── Features/     기능별 로직(미디어, 시스템 수치, 트레이, 클립보드, 타이머, Claude 등)
├── Onboarding/   초기 설정, 권한 확인, Claude Code 연결
└── Support/      SMC 읽기(C)
scripts/          실행, DMG, Claude Code 연결 스크립트
project.yml       XcodeGen 프로젝트 정의
```

상태는 `@Observable`인 `AppModel` 하나에 모았습니다. 기능별 스토어가 값을 바꾸면 SwiftUI 뷰가 따라 그리고, 창과 마우스 처리는 AppKit 쪽 `NotchWindowController`가 맡습니다.

## 설치

1. [Releases](https://github.com/h1nqno/Notchly/releases)에서 `Notchly-<버전>.dmg`를 받습니다.
2. DMG를 열고 `Notchly`를 `Applications` 폴더로 끌어 놓습니다.
3. 응용 프로그램 폴더에서 Notchly를 엽니다.

Apple 개발자 인증서로 서명하거나 공증하지 않은 앱이라, 처음 열 때 macOS가 한 번 막습니다. 경고 창을 닫고 **시스템 설정 → 개인정보 보호 및 보안**에서 **"그래도 열기"**를 누르면 다음부터는 바로 실행됩니다.

처음 실행하면 초기 설정 창이 뜹니다. 쓰려는 기능의 권한만 허용하면 됩니다.

| 권한 | 쓰는 기능 |
|---|---|
| 캘린더 | 일정 표시, 노치에서 일정 추가 |
| 블루투스 | AirPods 같은 오디오 기기의 연결과 배터리 표시 |
| 다운로드 폴더 | 받는 중인 파일 진행률 표시(파일 이름과 크기만 읽음) |
| 자동화(Music, Spotify) | 재생 정보 읽기와 재생 제어 |
| 시스템 오디오 녹음 | 이퀄라이저가 실제 소리에 반응 |
| 관리자(처음 한 번) | 맥북을 덮어도 계속 실행. 집중 탭에서 처음 실행할 때 물어봄 |

### Claude Code 연결

초기 설정이나 **설정 → Claude**의 **연결** 버튼을 누르면 됩니다. 연결한 뒤에는 Claude Code 세션을 새로 시작해야 적용됩니다. 스크립트는 `jq`를 씁니다. macOS 15 이상에는 기본으로 들어 있고, macOS 14라면 설치해야 합니다.

```bash
brew install jq
```

터미널에서 직접 연결할 수도 있습니다.

```bash
scripts/install-claude-hook.sh
```

```bash
scripts/install-claude-statusline.sh
```

## 소스에서 빌드

Xcode 16 이상과 [XcodeGen](https://github.com/yonaskolb/XcodeGen)이 필요합니다.

```bash
brew install xcodegen
```

```bash
git clone https://github.com/h1nqno/Notchly.git && cd Notchly && scripts/run.sh
```

`scripts/run.sh`는 Xcode 프로젝트를 만들어 Debug로 빌드한 뒤, 실행 중인 Notchly를 끄고 새로 띄웁니다. 개발 빌드는 임시(ad-hoc) 서명이라 다시 빌드할 때마다 macOS가 권한을 다시 물을 수 있습니다.

배포용 DMG는 아래 스크립트로 만듭니다. Release로 universal(arm64 + x86_64) 앱을 빌드하고 서명과 아키텍처를 확인한 다음 `dist/Notchly-<버전>.dmg`를 만듭니다.

```bash
scripts/make-dmg.sh
```

## 알려진 제한

- 미디어는 Apple Music과 Spotify만 지원합니다. 브라우저에서 재생하는 음악은 잡지 못합니다.
- 볼륨이나 밝기를 바꾸면 macOS 기본 표시도 함께 나타납니다.
- 덮어도 계속 실행은 관리자 권한을 허용하지 않으면 도중에 잠들 수 있습니다. 켜 둔 채 가방에 넣으면 열이 빠지지 않아 뜨거워질 수 있습니다.
- 밝기는 비공개 프레임워크에, 전력은 SMC 값에 기대고 있어서 macOS 업데이트로 동작이 바뀔 수 있습니다.
- Fable 한도는 `get_usage` 요청을 지원하는 Claude Code가 있어야 보입니다(2.1.354에서 확인). 문서에 없는 요청이라 Claude Code가 바뀌면 동작하지 않을 수 있고, 그때는 상태 표시줄로 받은 5시간·주간 값만 표시합니다.
