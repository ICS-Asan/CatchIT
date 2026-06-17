# CLAUDE.md — CatchIT

> macOS 메뉴바 뉴스 리더. 1인 사이드 프로젝트.

## Project Documents

- `../PRD.md` — 제품 요구사항
- `../ARCHITECTURE.md` — 모듈 구조, 데이터 모델, 어댑터 인터페이스

## Build Verification

- 큰 리팩토링 직후, SourceKit 진단이 모호할 때, 또는 마지막 손질 단계에서 `xcodebuild` 실행 가능.
- 매 편집마다 자동 빌드는 지양 (반복 비용).

```bash
# 일반 빌드
xcodebuild -project CatchIT.xcodeproj -scheme CatchIT -destination "platform=macOS" build

# 캐시 살린 빠른 검증
xcodebuild -project CatchIT.xcodeproj -scheme CatchIT -destination "platform=macOS" build 2>&1 | tail -80
```

## Architecture (요약)

- **Layer**: `Features/` (SwiftUI) → `Core/` (순수 Swift, 테스트 용이)
- **State**: `@MainActor @Observable AppState` 단일 진실 (`App/AppState.swift`)
- **Fetch**: `FeedAdapter` 프로토콜 → `RSSFeedAdapter` / `AnthropicAdapter` / `HuggingFacePapersAdapter` → `FeedFetcher` 가 병렬 호출 + 1s/2s/4s 백오프
- **Storage** (예정): `~/Library/Application Support/CatchIT/*.json` + `UserDefaults`
- **Sync**: ADP 미가입 → iCloud 안 씀. JSON Export/Import로 디바이스 간 이동.

## Code Conventions

- SwiftUI + `@Observable` (macOS 15 deployment)
- 모델은 `Sendable` + `Codable` 기본
- `Article.id = sha256(sourceID|url)` — dedup 자연 처리
- 에러 노출: 사이드바 소스 옆 `⚠︎` + tooltip
