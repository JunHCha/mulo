---
id: 002
title: GPL 참고 프로젝트와의 코드 경계
status: Accepted
date: 2026-07-23
deciders: JunHCha
---

# 002. GPL 참고 프로젝트와의 코드 경계

## Context

Process Tap API는 문서가 빈약해 실제 동작을 오픈소스 구현에서 배워야 했다.
가장 참고할 만한 두 프로젝트의 라이선스가 서로 다르다.

| 프로젝트 | 라이선스 | 가진 것 |
|----------|----------|---------|
| [AudioCap](https://github.com/insidegui/AudioCap) | BSD-2 | tap 생성 → aggregate → IOProc 기본 흐름 |
| [FineTune](https://github.com/ronitsingh10/FineTune) | GPL-3 | tap 오디오를 **다른 장치의 특정 채널로 내보내는** 실전 노하우 |

Mulo에 정확히 필요한 지식은 FineTune 쪽에 있었다. 하지만 GPL-3 코드를 복사하면
Mulo 전체가 GPL이 되어 MIT로 배포할 수 없다.

## Decision

라이선스별로 다르게 다룬다.

- **AudioCap (BSD-2)**: 코드를 차용한다. `CoreAudioSupport.swift`와
  `ProcessTapRouter.swift` 상단에 출처와 라이선스를 주석으로 남기고,
  `ThirdPartyLicenses.md`에 BSD-2 전문을 싣는다
- **FineTune (GPL-3)**: 코드를 **복사하지 않는다.** 읽고 이해한 뒤 직접 구현한다.
  가져온 것은 다음 사실들이다
  - aggregate가 stacked면 멀티채널이 스테레오로 축소된다 → non-stacked 사용
  - tap은 입력 버퍼 목록의 마지막에 온다
  - duplex 장치는 `IOProcStreamUsage`로 하드웨어 입력을 꺼야 마이크 권한을 피한다

프로젝트 라이선스는 **MIT**로 한다. BSD-2와 호환되며, 고지 유지 의무는
`ThirdPartyLicenses.md`로 이행한다.

## Alternatives

### 프로젝트 전체를 GPL-3로 배포하고 FineTune 코드를 자유롭게 차용

FineTune의 검증된 구현을 그대로 쓸 수 있어 빠르다.

기각 이유: 개인 도구를 GPL로 묶을 이유가 없다. FineTune은 EQ·볼륨·크로스페이드까지
갖춘 훨씬 큰 앱이라 필요한 부분만 떼어내도 결국 전체 구조에 얽힌다. 배운 사실
자체는 몇 문장으로 요약되는 API 동작 지식이고, 이는 저작권 보호 대상이 아니다.

### AudioCap만 참고하고 FineTune은 아예 보지 않기

라이선스 오염 위험이 원천적으로 없다.

기각 이유: AudioCap은 **녹음** 예제라 tap 오디오를 파일에 쓰는 것까지만 다룬다.
다른 장치의 특정 채널로 내보내는 부분은 없다. 그 지식 없이는 stacked aggregate로
만들어 멀티채널이 스테레오로 축소되는 문제를 한참 헤맸을 것이다.

## Consequences

### Positive

- MIT로 자유롭게 배포할 수 있다
- 차용 코드의 범위가 파일 단위로 명확히 문서화되어 있다
- 직접 구현하면서 아키텍처를 완전히 이해하게 됐다. 문제가 생겨도 남의 코드를
  추측하지 않고 고칠 수 있다

### Negative

- FineTune이 이미 해결한 문제(크로스페이드 장치 전환, 샘플레이트 변경 대응 등)를
  다시 만나면 처음부터 풀어야 한다
- "읽고 직접 구현"의 경계는 원리적으로 회색지대다. 이 프로젝트에서는 API 동작
  사실만 가져오고 코드 구조·명명·알고리즘은 독립적으로 작성해 경계를 지켰다

### 유지 규칙

앞으로 코드를 참고할 때 라이선스를 먼저 확인한다. GPL/AGPL 프로젝트에서는 코드를
복사하지 않는다. BSD/MIT/Apache 코드를 차용하면 같은 커밋에서
`ThirdPartyLicenses.md`를 갱신한다.

## References

- `ThirdPartyLicenses.md`, `LICENSE`
- `docs/domain/coding-style.md` — 라이선스 경계 절
- [ADR-001](001-core-audio-process-tap.md)
