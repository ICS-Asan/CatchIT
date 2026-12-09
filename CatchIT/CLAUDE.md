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

# 유닛 테스트 (CatchITTests, Swift Testing) — CatchIT 스킴(⌘U) 또는 테스트 전용 CatchITTests 스킴
xcodebuild -project CatchIT.xcodeproj -scheme CatchITTests -destination "platform=macOS" test
```

- 서명 팀은 커밋하지 않음: `Config/Local.xcconfig.example` → `Config/Local.xcconfig`(gitignore)로 복사해 `DEVELOPMENT_TEAM` 지정. `Config/Shared.xcconfig`가 `#include?`로 읽음.
- Local.xcconfig가 없거나 인증서가 없으면 `CODE_SIGNING_ALLOWED=NO`를 붙여 빌드/테스트.
- Xcode Signing 탭에서 팀을 바꾸면 pbxproj에 다시 기록되므로, 팀 변경은 Local.xcconfig에서 할 것.

## Architecture (요약)

- **Layer**: `Features/` (SwiftUI) → `Core/` (순수 Swift, 테스트 용이)
- **State**: `@MainActor @Observable AppState` 단일 진실 (`App/AppState.swift`)
- **Fetch**: `FeedAdapter` 프로토콜 → `RSSFeedAdapter` / `AnthropicAdapter` / `HuggingFacePapersAdapter` → `FeedFetcher` 가 병렬 호출 + 1s/2s/4s 백오프
- **후처리**: `ArticleProcessing.merge` — firstSeenAt 이어받기, 최신순 정렬, 소스당 50개
- **Storage**: Application Support `CatchIT/{bookmarks,feed-cache}.json` (Sandbox 컨테이너) + `UserDefaults`
- **소스 추가**: `SourcesRegistry.defaults`에 항목 추가 (RSS 아니면 `makeAdapter`에 분기)
- **Sync**: ADP 미가입 → iCloud 안 씀. JSON Export/Import로 디바이스 간 이동.

## Code Conventions

- SwiftUI + `@Observable` (macOS 15 deployment)
- 모델은 `Sendable` + `Codable` 기본
- `Article.id = sha256(sourceID|url)` — dedup 자연 처리
- 에러 노출: 사이드바 소스 옆 `⚠︎` + tooltip
- 테스트할 로직은 `Core/`의 `nonisolated` 순수 함수로 분리 (예: `ArticleProcessing`, `BackupMerge`). 네트워크는 `StubURLProtocol`로 대체
