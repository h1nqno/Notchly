# Notchly

MacBook의 노치를 작은 대시보드로 바꿔 주는 macOS 앱입니다.
노치에 마우스를 올리면 열리고, 벗어나면 닫힙니다. 닫혀 있을 때는 노치 양옆에 재생 중인 음악, 타이머, 다운로드, Claude Code 작업 상태 같은 정보가 짧게 표시됩니다.

- macOS 14 이상, Apple Silicon·Intel 겸용
- 노치가 없는 화면에서는 메뉴 막대 가운데에 가상 노치로 동작
- 메뉴 막대 아이콘 없이 노치 우클릭 메뉴로 설정·종료

## 기능

### 열린 노치의 탭

| 탭 | 내용 |
|---|---|
| 홈 | CPU, 메모리, 네트워크(업·다운로드), 전력(W), Claude 요금제 사용량(5시간·주간) |
| 미디어 | Apple Music·Spotify 재생 정보와 제어, 캘린더 일정(노치에서 바로 추가), 날씨(직접 고른 도시) |
| 트레이 | 노치로 끌어다 놓은 파일 보관, 다시 끌어내기, 우클릭으로 형식 변환(이미지·영상·오디오) |
| 클립보드 | 복사한 텍스트·이미지 기록(비밀번호 관리자가 숨김 표시한 항목은 기록하지 않음) |
| 집중 | 여러 개 동시에 도는 타이머(눈금자·직접 입력), 알람 소리, 할 일 목록 |
| 단축어 | 고정한 macOS 단축어를 버튼으로 실행 |

탭마다 노치 크기가 다르고, 탭을 바꾸면 스프링 애니메이션으로 크기가 바뀝니다. 각 탭에 표시할 카드·타일은 설정에서 고를 수 있습니다.

### 닫힌 노치 양옆 표시

- **라이브 액티비티:** 재생 중인 음악(실제 소리에 반응하는 이퀄라이저), 진행 중인 타이머, 다운로드 진행률, Claude Code 작업 상태(작업 중·확인 필요)
- **잠깐 뜨는 알림:** 볼륨, 밝기, 충전기 연결, 블루투스 기기 연결·해제, 타이머 완료, 다운로드 완료
- **펼쳐지는 알림:** AirPods 연결(왼쪽·오른쪽·케이스 배터리), Claude Code 작업 완료(프로젝트와 마지막 응답 첫 줄)

### 그 밖에

- 전체 화면 앱에서는 노치 숨김
- 테마(검정·유리), 모서리 둥글기, 그림자, 닫힌 노치 폭 보정
- 열기·닫기 지연 시간, 마우스를 올리면 열기 / 클릭해야 열기
- 로그인 시 자동 실행

## 설치

1. [Releases](https://github.com/h-wo9/Notchly/releases)에 올라온 `Notchly-<버전>.dmg`를 받거나, 아래 [DMG 만들기](#dmg-만들기)로 직접 만듭니다.
2. DMG를 열고 `Notchly`를 `Applications` 폴더로 끌어 놓습니다.
3. 응용 프로그램 폴더에서 Notchly를 엽니다.

### 처음 열 때 "확인되지 않은 개발자" 경고가 뜨면

Notchly는 Apple 개발자 인증서로 서명·공증하지 않은 앱이라 macOS가 처음 한 번 실행을 막습니다.

1. 경고 창에서 **완료**(또는 취소)를 누릅니다.
2. **시스템 설정 → 개인정보 보호 및 보안**으로 가서 아래쪽의 **"그래도 열기"**를 누릅니다.
3. 다시 확인 창이 뜨면 **열기**를 누릅니다.

한 번 열고 나면 다음부터는 바로 실행됩니다.

## 처음 실행: 초기 설정

처음 실행하면 초기 설정 창이 뜹니다.

1. **권한 허용:** 쓰려는 기능의 권한만 허용하면 됩니다.
2. **Claude Code 연결:** Claude Code를 쓴다면 버튼 하나로 연결합니다(아래 참고).
3. **로그인 시 실행** 여부를 고르고 시작합니다.

초기 설정은 노치 우클릭 → 설정 → 일반 → 초기 설정 **다시 열기**에서 언제든 다시 볼 수 있습니다.

### 권한과 쓰임새

| 권한 | 쓰는 기능 |
|---|---|
| 캘린더 | 일정 표시, 노치에서 일정 추가 |
| 블루투스 | AirPods 등 오디오 기기 연결·배터리 표시 |
| 다운로드 폴더 | 받는 중인 파일 진행률 표시(파일 이름과 크기만 읽음) |
| 자동화(Music·Spotify) | 재생 정보 읽기와 재생 제어 |
| 시스템 오디오 녹음 | 이퀄라이저가 실제 소리에 반응(실시간 분석만 하고 저장·전송하지 않음) |

위치 권한은 쓰지 않습니다. 날씨는 설정 → 미디어에서 고른 도시 기준입니다.

## Claude Code 연동

Claude Code를 쓰면 노치에 다음이 표시됩니다.

- **작업 상태:** 요청을 처리하는 동안 경과 시간, 권한 확인이 필요하면 빨간 "확인 필요"
- **작업 완료 알림:** 응답이 끝나면 프로젝트 이름과 마지막 응답 첫 줄
- **요금제 사용량:** 홈 탭에 5시간·주간 사용률과 리셋 시각(Pro·Max 구독)

연결은 초기 설정이나 **설정 → Claude**의 **연결** 버튼으로 합니다. Notchly는 `~/.claude/settings.json`을 백업(`settings.json.notchly-backup`)한 뒤 아래 항목만 추가합니다. 기존 설정과 다른 훅은 건드리지 않습니다.

- **훅:** `~/.claude/notchly-hook.sh` (요청 시작·권한 확인·도구 실행·응답 완료·세션 종료)
- **상태 표시줄:** `~/.claude/notchly-statusline.sh` (요금제 사용률을 받아 Notchly에 전달)

연결한 뒤에는 Claude Code 세션을 새로 시작해야 적용됩니다. 스크립트는 `jq`를 사용합니다. macOS 15 이상에는 기본으로 들어 있고, macOS 14라면 `brew install jq`로 설치하세요.

> **사용량 갱신 참고:** 요금제 사용률은 Claude Code 상태 표시줄로만 받을 수 있는데, 상태 표시줄은 터미널의 Claude Code에서만 실행됩니다. Claude 데스크톱 앱만 쓰는 동안에는 값이 갱신되지 않고, 갱신된 지 1시간이 넘으면 타일에 주황색으로 표시됩니다.

터미널에서 직접 연결하려면 다음 스크립트를 실행해도 됩니다.

```bash
scripts/install-claude-hook.sh
scripts/install-claude-statusline.sh
```

## 소스에서 빌드

필요한 것: Xcode 16 이상, [XcodeGen](https://github.com/yonaskolb/XcodeGen)

```bash
brew install xcodegen
git clone https://github.com/h-wo9/Notchly.git
cd Notchly
scripts/run.sh
```

`scripts/run.sh`는 Xcode 프로젝트를 만들고(Debug) 빌드한 뒤, 실행 중인 Notchly를 끄고 새로 띄웁니다. Xcode에서 작업하려면 `xcodegen generate` 후 `Notchly.xcodeproj`를 여세요. 프로젝트 설정은 `project.yml`에 있습니다.

> 개발 빌드는 임시(ad-hoc) 서명이라, 다시 빌드할 때마다 macOS가 권한을 다시 물을 수 있습니다.

### DMG 만들기

```bash
scripts/make-dmg.sh
```

Release로 universal(arm64 + x86_64) 앱을 빌드하고 `dist/Notchly-<버전>.dmg`를 만듭니다. 버전은 `project.yml`의 `CFBundleShortVersionString`을 따릅니다.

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
scripts/          실행·DMG·Claude Code 연결 스크립트
project.yml       XcodeGen 프로젝트 정의
```

## 알려진 제한

- 미디어는 Apple Music과 Spotify만 지원합니다(브라우저 재생은 지원하지 않음).
- 볼륨·밝기를 바꾸면 macOS 기본 표시도 함께 나타납니다.
- 밝기는 비공개 프레임워크(DisplayServices), 전력은 SMC 값을 **읽기 전용**으로 사용합니다. macOS 업데이트로 동작이 바뀔 수 있습니다.
- Claude 요금제 사용량은 터미널 Claude Code를 쓸 때만 갱신됩니다.
