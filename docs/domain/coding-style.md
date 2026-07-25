# Coding Style

## 기술 스택

| 항목 | 값 |
|------|-----|
| 언어 | Swift (tools 6.0, `swiftLanguageMode(.v5)`) |
| 빌드 | Swift Package Manager |
| 최소 OS | macOS 15.0 (Process Tap API 자체는 14.4+) |
| UI | SwiftUI `MenuBarExtra` |
| 오디오 | CoreAudio / AudioToolbox (직접 호출, 래퍼 라이브러리 없음) |
| 테스트 | XCTest |
| 외부 의존성 | **없음** |

`swiftLanguageMode(.v5)`를 쓰는 이유: Swift 6의 엄격한 동시성 검사가 Core Audio의
C 콜백 경계와 충돌한다. IOProc 콜백은 언어 수준 격리가 아니라 아래 실시간 규칙으로
보호한다.

## 실시간 오디오 규칙 (최우선)

IOProc 콜백 안에서는 **절대** 하지 않는다.

- 힙 할당 (배열 생성, 문자열 보간, `Array.map`)
- 락, 세마포어, `DispatchQueue.sync`
- 로깅 (`Logger`, `print`)
- Objective-C 메시지 전송, Swift 런타임 동적 캐스트

지켜야 할 것.

- 콜백에서 쓸 값은 `activate()` 시점에 **지역 상수로 캡처**한다
  (`ProcessTapRouter.startIO()`의 `leftChannel`/`rightChannel` 참고)
- 콜백 본체는 `static` 함수로 분리해 `self` 캡처 자체를 없앤다
- 출력 버퍼는 항상 먼저 zero-fill한다. 쓰지 않은 채널에 이전 프레임이 남으면
  다른 앱 소리가 새어 나온다

## 테스트 가능성

**하드웨어에 의존하지 않는 로직은 순수 함수로 분리한다.** `ChannelMixer`가 그
경계다. 샘플 복사·플래그 계산처럼 틀리면 조용히 깨지는 코드는 전부 여기 모아
XCTest로 검증하고, 실제 Core Audio 객체를 만드는 코드는 얇게 유지한다.

Core Audio 객체를 만드는 코드에는 테스트를 쓰지 않는다. 실제 장치와 권한이 필요해
CI에서 재현할 수 없고, 목(mock)을 세워봐야 HAL의 실제 동작을 흉내 내지 못한다.

## 오류 처리

- `String: LocalizedError` 확장을 사용해 `throw "메시지"` 형태로 던진다
- `OSStatus`는 **반드시 메시지에 포함**한다. Core Audio 오류는 코드 없이는 진단이
  불가능하다 (`throw "Aggregate device 생성 실패 (OSStatus \(err))"`)
- 사용자에게 보이는 오류 메시지는 **한국어**로, 해결 방법을 함께 적는다
  (권한 거부 시 시스템 설정 경로 안내)
- 치명적이지 않은 실패는 `logger.warning`으로 남기고 진행한다
  (예: IOProcStreamUsage 설정 실패 → 오디오는 정상, 마이크 프롬프트만 뜰 수 있음)
- 규칙 하나의 실패가 다른 규칙에 영향을 주지 않아야 한다

## 명명과 주석

- 주석은 **코드가 스스로 말할 수 없는 제약**만 적는다. "왜 non-stacked인가",
  "왜 마지막 버퍼가 tap인가" 같은 것. 코드를 그대로 옮긴 주석은 쓰지 않는다
- 사용자에게 보이는 문자열은 한국어, 식별자와 로그는 영어
- 채널은 내부적으로 **0-based**, UI 표시는 **1-based**(`pairLabel`)

## 커밋

- 제목은 한국어 한 줄 요약, 본문에 배경과 근거
- 라이선스 고지가 필요한 코드를 차용하면 같은 커밋에서
  `ThirdPartyLicenses.md`를 갱신한다

## 라이선스 경계

- **MIT 프로젝트다.** BSD-2/MIT 코드는 고지를 유지하면 차용할 수 있다
- **GPL 코드는 복사하지 않는다.** FineTune(GPL-3)은 아키텍처를 읽고 이해한 뒤
  직접 구현했다. 이 경계를 넘으면 프로젝트 전체가 GPL이 된다
- 차용한 파일 상단에는 출처와 라이선스를 주석으로 남긴다
