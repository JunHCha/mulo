# Architecture Decision Records

코드만 봐서는 재현할 수 없는 "왜 이 선택을 했는가"를 기록한다.

| ID | 상태 | 제목 | 날짜 |
|----|------|------|------|
| [001](001-core-audio-process-tap.md) | Accepted | Core Audio Process Tap으로 앱별 오디오 캡처 | 2026-07-23 |
| [002](002-gpl-reference-boundary.md) | Accepted | GPL 참고 프로젝트와의 코드 경계 | 2026-07-23 |

## 규칙

- 파일명은 `NNN-kebab-case-title.md` (3자리 zero-padded)
- ADR은 **불변**이다. 내용을 고치는 대신 새 ADR로 supersede 한다
- Alternatives는 최소 2개, Consequences는 장단점 모두 적는다

새 ADR: `/domain-docs adr new <title>`
