# Mulo

*[English](README.md) · 한국어*

Safari / Chrome의 재생 사운드만 오디오 인터페이스(예: Topping E 시리즈)의 잉여
playback 채널로 라우팅하는 macOS 메뉴바 앱. 시스템 기본 출력(다른 앱 사운드)은
그대로 유지됩니다. [Loopback](https://rogueamoeba.com/loopback/)의 브라우저 라우팅
용도만 잘라낸 무료 대체제입니다.

- 가상 오디오 드라이버(BlackHole 등)·커널 확장 불필요
- macOS 14.4+의 Core Audio **Process Tap** API 사용 (이 프로젝트는 macOS 15+ 타깃)
- 브라우저별로 다른 채널 쌍 지정 가능 (예: Safari → 3-4, Chrome → 5-6)

## 사용법

```bash
./build.sh --run
```

1. 메뉴바의 파형 아이콘 클릭
2. **출력 장치**에서 오디오 인터페이스 선택 (USB 멀티채널 장치가 자동으로 기본 선택됨)
3. Safari / Chrome 행에서 토글 ON, 채널 쌍(예: `3-4`) 선택
4. 첫 활성화 시 **화면 및 시스템 오디오 녹음** 권한 프롬프트가 뜨면 허용
   (거부했다면: 시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 녹음)

`기본 출력 음소거`(기본 ON)를 끄면 브라우저 사운드가 기본 출력과 지정 채널 양쪽에서
동시에 재생됩니다.

브라우저를 껐다 켜거나 장치를 뽑았다 꽂으면 자동으로 재연결됩니다.

## 동작 원리

1. Core Audio 프로세스 목록에서 브라우저의 오디오 헬퍼 프로세스를 번들 ID prefix로
   찾습니다 (Safari 오디오는 `com.apple.WebKit.GPU`, Chrome은
   `com.google.Chrome.helper`에서 재생됨).
2. `CATapDescription(stereoMixdownOfProcesses:)` + `AudioHardwareCreateProcessTap`으로
   해당 프로세스들의 오디오만 캡처하는 tap을 만듭니다. `mutedWhenTapped`라서 기본
   출력에서는 음소거됩니다.
3. 대상 출력 장치를 감싼 private aggregate device(non-stacked)를 만들고 tap을
   연결합니다. IOProc 콜백에서 tap 스테레오 프레임을 선택한 출력 채널 쌍에
   복사합니다. 나머지 채널은 무음이므로 같은 장치의 메인 출력(1-2)과 간섭하지
   않습니다.
4. duplex 인터페이스의 하드웨어 입력 스트림은 `kAudioDevicePropertyIOProcStreamUsage`로
   비활성화해 마이크 권한 프롬프트를 피합니다.

자세한 내용은 [docs/domain/architecture.md](docs/domain/architecture.md)와
[ADR-001](docs/domain/decisions/001-core-audio-process-tap.md) 참고.

## 개발

```bash
swift build        # 빌드
swift test         # 단위 테스트 (채널 복사/매칭 로직)
./build.sh         # build/Mulo.app 생성 (ad-hoc 서명)
```

`swift run`으로는 동작하지 않습니다. Process Tap API가 `Info.plist`와 코드 서명을
요구하므로 반드시 `./build.sh`로 앱 번들을 만들어야 합니다.
자세한 내용은 [docs/domain/build-test.md](docs/domain/build-test.md) 참고.

## 알려진 제한

- Safari 매칭은 `com.apple.WebKit.*` 헬퍼 전체를 포함하므로, WebKit을 쓰는 다른
  앱(예: 일부 미니 브라우저)의 오디오가 함께 라우팅될 수 있습니다.
- 장치 샘플레이트 변경 시 자동 재구성은 하지 않습니다 (토글 OFF→ON으로 재생성).

## 참고한 오픈소스

- [insidegui/AudioCap](https://github.com/insidegui/AudioCap) (BSD-2) — process tap
  생성 코드 차용, [ThirdPartyLicenses.md](ThirdPartyLicenses.md) 참고
- [ronitsingh10/FineTune](https://github.com/ronitsingh10/FineTune) (GPL-3) — 멀티채널
  라우팅 아키텍처 아이디어만 참고 (코드 미포함)

## 라이선스

[MIT](LICENSE). AudioCap에서 차용한 부분은 BSD-2 고지를 유지해야 합니다
([ThirdPartyLicenses.md](ThirdPartyLicenses.md)).
