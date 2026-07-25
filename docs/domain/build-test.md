# Build & Test

## 요구 사항

- macOS 15.0 이상
- Xcode 26 (Swift tools 6.0)
- 외부 의존성 없음 — `swift build`만으로 빌드된다

## 명령

```bash
swift build              # 디버그 빌드
swift test               # 단위 테스트 10개 (하드웨어 불필요)
swift build -c release   # 릴리스 빌드
./build.sh               # build/Mulo.app 생성 (ad-hoc 서명)
./build.sh --run         # 생성 후 바로 실행
```

## 앱 번들이 필요한 이유

`swift run`으로는 **동작하지 않는다.** Process Tap API는 두 가지를 요구한다.

1. `Info.plist`의 `NSAudioCaptureUsageDescription` — 없으면 권한 요청 자체가 실패
2. 코드 서명 — 권한(TCC) 부여는 서명된 번들 단위로 기록된다

`build.sh`가 `.build/release/Mulo` 바이너리와 `Resources/Info.plist`를 묶어
`build/Mulo.app`을 만들고 ad-hoc 서명(`codesign --sign -`)한다.
`LSUIElement`가 true라 Dock에 뜨지 않고 메뉴바에만 나타난다.

## 첫 실행 시 권한

첫 라우팅 활성화 시 **"화면 및 시스템 오디오 녹음"** 권한 프롬프트가 뜬다.
거부했다면 시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 녹음에서
Mulo를 허용한다.

ad-hoc 서명은 빌드마다 서명이 달라질 수 있어, 재빌드 후 권한을 다시 요구할 수 있다.
그럴 때는 목록에서 기존 Mulo 항목을 지우고 다시 허용한다.

## 테스트 범위

| 테스트 | 대상 |
|--------|------|
| `ChannelMixerRenderTests` (5) | 샘플 복사 수학 — 채널 오프셋, 모노 복제, 프레임 불일치, 범위 밖 채널 |
| `InputStreamUsageTests` (2) | IOProcStreamUsage 플래그 계산 |
| `BrowserTargetMatchingTests` (3) | 번들 ID prefix 매칭, 채널 쌍 라벨 |

Core Audio 객체를 실제로 만드는 경로(`ProcessTapRouter.activate()`,
`RoutingEngine.rebuild()`)는 자동 테스트가 없다. 실제 장치와 TCC 권한이 필요해
CI에서 재현할 수 없다. 이 부분은 수동 검증에 의존한다.

## 수동 검증 절차

Topping E 시리즈에서 아래 절차로 검증 완료(2026-07-25). 코드 변경 후 재확인용.

1. `./build.sh --run`
2. 메뉴바 아이콘 → 출력 장치에서 오디오 인터페이스 선택
3. Safari 토글 ON, 채널 `3-4` 선택 → 권한 허용
4. Safari에서 오디오 재생 → 상태가 초록 `라우팅 중 → 채널 3-4`인지 확인
5. 인터페이스의 해당 채널에서 소리가 나는지, 기본 출력에서는 안 나는지 확인
6. 다른 앱(음악 등) 소리는 기본 출력으로 계속 나오는지 확인

멀티채널 인터페이스가 없으면 BlackHole 2ch를 대상으로 채널 1-2 라우팅까지는
확인할 수 있다.

## 진단

```bash
log show --process Mulo --last 5m --style compact | grep -i mulo
```

`com.junhyeong.mulo` subsystem으로 로그가 남는다. Core Audio 실패는 항상
`OSStatus` 숫자를 포함하므로 그 값으로 원인을 좁힌다.

정리되지 않은 aggregate 장치가 의심되면 `system_profiler SPAudioDataType`에
`Mulo-`로 시작하는 장치가 남아 있는지 확인한다. private aggregate라 정상적으로는
보이지 않아야 한다.
