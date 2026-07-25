# Source Index

전체 1,171줄 (테스트 141줄 포함). 파일별 핵심 진입점.

## MuloCore

### `CoreAudioSupport.swift` (208줄)

Core Audio의 C API를 Swift에서 쓰기 위한 얇은 래퍼. AudioCap(BSD-2)에서 차용·확장.

| 심볼 | 역할 |
|------|------|
| `AudioObjectID.readProcessList()` | `kAudioHardwarePropertyProcessObjectList` |
| `AudioObjectID.readDeviceList()` | `kAudioHardwarePropertyDevices` |
| `readChannelCount(scope:)` | 스트림 설정에서 채널 수 합산 — 잉여 채널 판단의 근거 |
| `readStreamCount(scope:)` | IOProcStreamUsage 계산에 필요 |
| `read/readString/readBool/readArray` | 제네릭 프로퍼티 접근 |
| `AudioPropertyListener` | 리스너 블록을 RAII로 감싼 클래스 (deinit에서 제거) |

`String: LocalizedError` 확장으로 문자열을 그대로 `throw`할 수 있다.

### `ChannelMixer.swift` (52줄)

**하드웨어 없이 테스트 가능한 순수 함수만** 모아둔 곳. 실시간 경로의 정확성을
여기서 검증한다.

- `render(tap:tapChannels:tapFrames:output:outputChannels:outputFrames:outputChannelBase:leftChannel:rightChannel:)`
  — 인터리브 Float32 복사. 모노 tap은 양쪽에 복제, 프레임 수 불일치는 최솟값 사용,
  범위 밖 채널은 무시. `outputChannelBase`로 여러 출력 버퍼에 걸친 채널 인덱싱 처리.
- `inputStreamUsage(inputStreamCount:tapStreamCount:)` — 후행 tap 스트림만 1,
  앞의 하드웨어 입력은 0. 끌 것이 없으면 `nil`.

### `RouteRule.swift` (63줄)

- `BrowserTarget` — 번들 ID **prefix** 목록으로 매칭. Safari 오디오는
  `com.apple.WebKit.GPU`에서, Chrome은 `com.google.Chrome.helper`에서 재생되므로
  prefix가 아니면 잡히지 않는다. `matches()`는 `com.google.Chromecast` 같은 오탐을
  막기 위해 정확히 일치하거나 `prefix + "."`로 시작할 때만 참.
- `BrowserTarget.presets` — Safari, Chrome
- `RouteRule` (`Codable`) — targetID, enabled, channelPairIndex(0-based 쌍), muteOriginal
- `RouteStatus` — idle / waitingForApp / active / failed

### `AudioDeviceMonitor.swift` (67줄)

- `OutputDevice` — id, uid, name, outputChannels, transportType. `stereoPairCount`,
  `pairLabel(_:)`(0 → "1-2")
- `suggestedDevice()` — 멀티채널 USB → USB → 비내장 순으로 기본값 추천
- `kAudioHardwarePropertyDevices` 리스너로 연결/해제 감지

### `AudioProcessMonitor.swift` (42줄)

- `processObjectIDs(matching:)` — 타깃에 매칭되는 프로세스 객체 ID, **정렬해서** 반환
  (RouterKey 비교가 순서에 흔들리지 않도록)
- `kAudioHardwarePropertyProcessObjectList` 리스너로 브라우저 실행/종료 감지

### `ProcessTapRouter.swift` (239줄)

규칙 하나당 하나. tap → aggregate → IOProc 수명을 통째로 소유한다.

| 메서드 | 설명 |
|--------|------|
| `activate()` | 채널 범위 검증 → createTap → createAggregate → startIO. 실패 시 롤백 |
| `createTap()` | `CATapDescription(stereoMixdownOfProcesses:)`, `.mutedWhenTapped`, `isPrivate` |
| `createAggregate()` | non-stacked private aggregate. 블루투스면 드리프트 보정 off |
| `startIO()` | IOProc 등록 → `disableHardwareInputStreams()` → `AudioDeviceStart` |
| `render(input:output:...)` | **static, 실시간 스레드.** 출력 zero-fill → 마지막 입력 버퍼를 tap으로 간주 → 버퍼별 채널 base 누적하며 복사 |
| `disableHardwareInputStreams()` | 가변 길이 C 구조체 `AudioHardwareIOProcStreamUsage`를 직접 조립 |
| `invalidate()` | 역순 해제. `deinit`에서도 호출, 재호출 안전 |

### `RoutingEngine.swift` (199줄)

`@MainActor @Observable`. UI가 바인딩하는 유일한 상태.

- `rules`, `selectedDeviceUID` — `didSet`에서 저장 + `scheduleRebuild()`
- `scheduleRebuild()` — 300ms 디바운스 (장치 변경 시 이벤트 폭주 방지)
- `rebuild()` — `RouterKey` 비교로 변경분만 재생성, 나머지 라우터는 유지
- `shutdown()` — 종료 전 전체 해제

## Mulo (UI)

- `MuloApp.swift` (16줄) — `MenuBarExtra`, `.window` 스타일
- `MenuView.swift` (144줄) — 장치 Picker, 브라우저별 `RuleRow`(토글·채널·상태 점·
  음소거 체크박스). 상태는 `engine`에서 읽고 쓰기는 `engine.update(_:)`로만.

## Tests (141줄)

`MuloCoreTests.swift` — 10개 테스트, 하드웨어 불필요.

- `ChannelMixerRenderTests` (5) — 스테레오→3-4 채널, 모노 복제, 프레임 불일치,
  버퍼 분할 시 채널 base 오프셋, 범위 밖 채널
- `InputStreamUsageTests` (2) — duplex 3스트림 → `[0,0,1]`, 끌 것 없으면 nil
- `BrowserTargetMatchingTests` (3) — WebKit 헬퍼 매칭, Chromecast 오탐 방지, 쌍 라벨
