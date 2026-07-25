---
id: 001
title: Core Audio Process Tap으로 앱별 오디오 캡처
status: Accepted
date: 2026-07-23
deciders: JunHCha
---

# 001. Core Audio Process Tap으로 앱별 오디오 캡처

## Context

Topping E 시리즈 오디오 인터페이스의 잉여 playback 채널(3-4 등)로 **브라우저
소리만** 보내야 한다. 다른 앱과 시스템 사운드는 기본 출력에 그대로 남아야 한다.

제약:

- Loopback(유료, $99)을 쓸 수 없다
- 커널 확장(kext)은 최신 macOS에서 사실상 불가능하고 설치 마찰이 크다
- 사용자가 별도 드라이버를 설치하지 않아도 동작해야 한다
- 대상은 macOS 15 (Process Tap API는 14.4부터 제공)

## Decision

macOS 14.4에서 추가된 Core Audio **Process Tap** API를 사용한다.

1. `CATapDescription(stereoMixdownOfProcesses:)` + `AudioHardwareCreateProcessTap`으로
   브라우저 오디오 헬퍼 프로세스의 출력만 캡처한다
2. 대상 출력 장치를 감싼 **private non-stacked aggregate device**를 만들고 이 tap을
   sub-tap으로 넣는다
3. IOProc 콜백에서 tap 프레임을 지정한 출력 채널 쌍에만 복사하고 나머지 채널은
   무음으로 둔다

`muteBehavior = .mutedWhenTapped`로 원본 경로에서는 소리가 사라지므로, 결과적으로
"브라우저 소리를 3-4 채널로 이동"이 된다.

## Alternatives

### BlackHole 등 가상 오디오 드라이버 경유

브라우저 출력을 BlackHole로 보내고 그것을 다시 인터페이스 채널로 라우팅한다.

기각 이유: macOS는 앱별 출력 장치 지정을 지원하지 않는다. "브라우저만 골라낸다"는
단계에서 결국 Process Tap이 필요하다. 가상 드라이버는 설치 마찰과 지연만 추가되고
문제의 핵심은 하나도 풀지 못한다.

### ScreenCaptureKit 앱 오디오 캡처 + AVAudioEngine 재생

`SCStream`으로 앱 오디오를 받아 `AVAudioEngine`으로 원하는 채널에 출력한다.

기각 이유: 화면 녹화 권한이라는 무거운 UX를 요구하고(사용자가 화면 캡처를
의심한다), 캡처 → 앱 → 재생 경로를 거치며 지연이 커진다. Process Tap은 HAL 안에서
처리되어 지연이 최소다. 또한 원본 음소거를 직접 제어할 수 없다.

## Consequences

### Positive

- 드라이버·커널 확장·관리자 권한 없이 앱 하나로 완결된다
- HAL 내부 경로라 지연이 최소이고, 브라우저별로 다른 채널을 지정할 수 있다
- 원본 음소거를 `muteBehavior` 한 줄로 제어할 수 있다

### Negative

- macOS 14.4 미만을 지원할 수 없다
- "화면 및 시스템 오디오 녹음" 권한이 필요하다. 오디오 라우팅 앱이 녹음 권한을
  요구하는 것이 사용자에게 의아하게 보일 수 있다
- API 문서가 빈약해 동작 대부분이 실험으로 확인된 것이다. 특히 aggregate를
  non-stacked로 만들어야 멀티채널이 유지된다는 점, tap이 입력 버퍼 목록의 마지막에
  온다는 점은 문서에 없다
- 앱 번들 + 코드 서명이 필수라 `swift run`으로 개발할 수 없다

### 파생 제약

duplex 인터페이스를 aggregate로 감싸면 macOS가 마이크 사용으로 오인해 권한을
요구한다. `kAudioDevicePropertyIOProcStreamUsage`로 하드웨어 입력 스트림을 미사용
처리해 회피한다.

## References

- [AudioCap](https://github.com/insidegui/AudioCap) — 이 API의 사실상 표준 레퍼런스
- `Sources/MuloCore/ProcessTapRouter.swift`
- [ADR-002](002-gpl-reference-boundary.md) — 참고 프로젝트의 라이선스 경계
