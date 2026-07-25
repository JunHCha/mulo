# Architecture

## 개요

Mulo는 Core Audio **Process Tap** API로 특정 브라우저 프로세스의 오디오만 가로채,
사용자가 지정한 출력 장치의 특정 스테레오 채널 쌍으로 내보내는 메뉴바 앱이다.
가상 오디오 드라이버나 커널 확장 없이 앱 프로세스 안에서 완결된다.

## 디렉토리 구조

```
Sources/
├── MuloCore/          라이브러리 — 오디오 로직 전체 (테스트 대상)
│   ├── CoreAudioSupport.swift    AudioObjectID 프로퍼티 접근 + 프로퍼티 리스너
│   ├── ChannelMixer.swift        샘플 복사 수학 (순수 함수, 하드웨어 불필요)
│   ├── RouteRule.swift           브라우저 프리셋 + 사용자 설정 모델
│   ├── AudioDeviceMonitor.swift  출력 장치 열거 + 변경 감지
│   ├── AudioProcessMonitor.swift Core Audio 프로세스 열거 + 변경 감지
│   ├── ProcessTapRouter.swift    tap/aggregate/IOProc 수명 관리 (규칙당 1개)
│   └── RoutingEngine.swift       상태 소유자, 라우터 생성·폐기 조율
└── Mulo/              실행 파일 — SwiftUI MenuBarExtra UI
    ├── MuloApp.swift
    └── MenuView.swift
```

UI(`Mulo`)는 `MuloCore`에 단방향 의존한다. `MuloCore`는 SwiftUI를 모르며
AudioToolbox/CoreAudio에만 의존하므로 UI 없이 테스트할 수 있다.

## 오디오 신호 경로

```
Safari/Chrome 오디오 헬퍼 프로세스
        │  CATapDescription(stereoMixdownOfProcesses:, muteBehavior: .mutedWhenTapped)
        ▼
   Process Tap  ─────────────────┐
                                 │  tap을 sub-tap으로 포함
   출력 장치 (Topping 등) ────────┤
                                 ▼
              private aggregate device (non-stacked)
                                 │  AudioDeviceCreateIOProcIDWithBlock
                                 ▼
                    IOProc 콜백 (HAL 실시간 스레드)
                    입력 버퍼 마지막 = tap 스테레오
                    → 출력 채널 [2n, 2n+1]에 복사, 나머지는 무음
```

핵심 제약 세 가지가 이 구조를 강제한다.

1. **aggregate는 non-stacked여야 한다.** stacked면 멀티채널 장치의 출력이 하나의
   스테레오 쌍으로 축소되어 3-4 같은 채널을 지정할 수 없다.
2. **tap은 입력 버퍼 목록의 마지막에 온다.** aggregate에서 하드웨어 입력 스트림
   뒤에 sub-tap 스트림이 붙기 때문이다.
3. **하드웨어 입력 스트림은 꺼야 한다.** duplex 인터페이스(마이크 입력이 있는 오디오
   인터페이스)를 감싸면 macOS가 마이크 사용으로 간주해 권한을 요구한다.
   `kAudioDevicePropertyIOProcStreamUsage`로 tap 스트림만 사용 표시한다.

## 제어 흐름

`RoutingEngine`이 유일한 상태 소유자다(`@MainActor @Observable`).

```
장치 변경 ─┐
프로세스 변경 ├─→ scheduleRebuild() ─(300ms 디바운스)─→ rebuild()
설정 변경 ─┘
```

`rebuild()`는 규칙별로 목표 상태(RouterKey: 프로세스 ID 집합 + 장치 UID + 채널 +
음소거 여부)를 계산하고, 기존 라우터의 키와 비교해 **달라진 것만** 재생성한다.
브라우저가 탭 하나를 더 열어 헬퍼 프로세스가 늘어나면 키가 바뀌므로 해당 라우터만
새로 만들어진다. 나머지는 오디오가 끊기지 않는다.

## 스레드 모델

| 영역 | 스레드 | 규칙 |
|------|--------|------|
| `RoutingEngine`, 모니터 콜백, UI | 메인 | `@MainActor` 격리 |
| `ProcessTapRouter` 설정/해제 | 메인 | activate/invalidate |
| IOProc 콜백 | HAL 실시간 스레드 | **할당·락·로그 금지** |

IOProc 콜백은 `ProcessTapRouter.render`(static) → `ChannelMixer.render`만 호출한다.
채널 인덱스는 activate 시점에 지역 상수로 캡처해 콜백이 `self`의 가변 상태를 읽지
않는다. 이 덕분에 콜백 경로에 동기화가 전혀 필요 없다.

## 자원 해제 순서

역순 해제를 지키지 않으면 커널에 좀비 장치가 남는다.

```
AudioDeviceStop → AudioDeviceDestroyIOProcID
→ AudioHardwareDestroyAggregateDevice → AudioHardwareDestroyProcessTap
```

`ProcessTapRouter.invalidate()`가 이 순서를 보장하며 `deinit`에서도 호출된다.
`activate()`는 중간 실패 시 `invalidate()`로 부분 생성분을 정리한 뒤 오류를 던진다.

## 상태 저장

`UserDefaults`에 두 키만 저장한다. 규칙은 JSON(`Codable`)으로 직렬화된다.

- `mulo.selectedDeviceUID` — 선택한 출력 장치 UID
- `mulo.rules` — `[RouteRule]`

장치는 ID가 아니라 **UID**로 저장한다. `AudioDeviceID`는 재부팅·재연결 시 바뀐다.
