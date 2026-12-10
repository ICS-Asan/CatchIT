# Catch IT — Architecture

> 경량 TRD. PRD([PRD.md](./PRD.md))의 "무엇을/왜"에 대한 "어떻게".

- **문서 버전**: v0.2 (v0.1 구현 기준으로 갱신)
- **작성일**: 2026-06-08 / **갱신**: 2026-12-09

---

## 1. 전체 구조

```
┌──────────────────────────────────────────┐
│   CatchITApp (MenuBarExtra + Settings)   │
│  ┌────────────────────────────────────┐  │
│  │  AppState (@MainActor @Observable) │  │
│  └────────────────────────────────────┘  │
└──────────────┬───────────────────────────┘
               │
        ┌──────┴────────────────────────────┐
        │                                   │
   ┌────▼─────┐                       ┌─────▼─────┐
   │ Features │                       │   Core    │
   │  - Feed  │  ───── 호출 ─────►   │  Feeds    │
   │  - Set.  │                       │  Models   │
   └──────────┘                       │  Storage  │
                                      │  Backup   │
                                      │  Updates  │
                                      └─────┬─────┘
                                            │
                                  ┌─────────┴────────┐
                                  ▼                  ▼
                          [ Local Files ]      [ Network ]
                          UserDefaults         RSS / HTML / JSON
                          Application Support  GitHub Releases API
```

- **단방향 의존**: Features → Core. Core는 SwiftUI 미의존 (순수 Swift, `nonisolated` 타입 위주 → 테스트 용이).
- **AppState**: 앱 전역 단일 진실. 소스 목록·소스별 글·북마크·새로고침/업데이트 상태를 보유.
- 프로젝트 기본 격리는 `MainActor` (`SWIFT_DEFAULT_ACTOR_ISOLATION`). Core 타입은 명시적으로 `nonisolated`.

---

## 2. 디렉토리 / 모듈 레이아웃

```
CatchIT/                          # Xcode 프로젝트 루트
├── CatchIT.xcodeproj             # 공유 스킴(xcshareddata)에 테스트 포함
├── CatchIT/
│   ├── App/
│   │   ├── CatchITApp.swift      # @main, MenuBarExtra(.window) + Settings scene, 신규 dot
│   │   └── AppState.swift        # 전역 상태, refresh / 자동 새로고침 / import·export
│   ├── Features/
│   │   ├── Feed/
│   │   │   └── FeedView.swift    # 사이드바(All·소스·Saved·읽은 글) + 검색 + 글 목록(우클릭·요약 미리보기) + 하단(버전·업데이트)
│   │   └── Settings/
│   │       ├── SettingsScene.swift
│   │       ├── GeneralTab.swift  # 자동 실행, 새로고침 주기, 업데이트 확인
│   │       ├── SourcesTab.swift
│   │       ├── BackupTab.swift   # Export / Import
│   │       ├── AboutTab.swift
│   │       └── LaunchAtLogin.swift
│   ├── Core/
│   │   ├── Models/               # Article, Source, Bookmark, ReadRecord(+ReadHistory), ReleaseInfo
│   │   ├── Feeds/
│   │   │   ├── FeedAdapter.swift       # protocol + FeedFetchError
│   │   │   ├── FeedFetcher.swift       # 병렬 fetch + 재시도
│   │   │   ├── ArticleProcessing.swift # firstSeenAt 이어받기·정렬·소스당 상한·새 글 판정
│   │   │   ├── ArticleSearch.swift     # 제목·소스 이름 검색
│   │   │   ├── SummaryText.swift       # 요약 HTML → 평문 정리·길이 제한
│   │   │   ├── SourcesRegistry.swift   # 기본 소스 목록 + 어댑터 선택
│   │   │   └── Adapters/
│   │   │       ├── RSSFeedAdapter.swift           # RSS 2.0 / Atom 범용
│   │   │       ├── AnthropicAdapter.swift         # /news HTML 스크랩
│   │   │       └── HuggingFacePapersAdapter.swift # daily_papers JSON API
│   │   ├── Storage/              # AppSupportPath, BookmarkStore, ReadHistoryStore, FeedCache, Preferences
│   │   ├── Backup/               # BackupBundle(스키마) + BackupMerge, BackupDocument(FileDocument)
│   │   └── Updates/              # UpdateChecker (GitHub Releases)
│   └── Assets.xcassets
└── CatchITTests/                 # Swift Testing 유닛 테스트 (앱 호스트)
```

---

## 3. 데이터 모델

```swift
// Core/Models/Source.swift
struct Source: Identifiable, Hashable, Codable, Sendable {
    let id: String          // "geeknews", "anthropic", ...
    let name: String        // 사용자 표기명
    let kind: Kind          // .rss / .htmlScrape (표기용, 어댑터 선택은 id 기준)
    let endpoint: URL
    var isEnabled: Bool
    let category: Category  // .news / .ai / .techBlog — 사이드바 그룹
}

// Core/Models/Article.swift
struct Article: Identifiable, Hashable, Codable, Sendable {
    let id: String          // sha256(sourceID|url)
    let sourceID: Source.ID
    let title: String
    let url: URL
    let publishedAt: Date?  // 소스에 따라 없을 수 있음
    let summary: String?
    var firstSeenAt: Date?  // 앱이 처음 가져온 시각 (ArticleProcessing이 채움)
    var effectiveDate: Date? { publishedAt ?? firstSeenAt }  // 정렬·신규 판단 기준
}

// Core/Models/Bookmark.swift
struct Bookmark: Identifiable, Codable, Hashable, Sendable {
    var id: Article.ID { article.id }
    let article: Article    // 스냅샷 보존
    let savedAt: Date
}
```

**식별자 규칙**: `Article.id = sha256("\(sourceID)|\(url.absoluteString)")`
- RSS의 `<guid>`는 소스마다 들쭉날쭉 → URL 기반이 가장 안정적.
- 동일 글이 두 번 fetch되어도 id가 같아 dedup 자연 처리.

---

## 4. 피드 수집

### 4.1 어댑터 프로토콜

```swift
protocol FeedAdapter: Sendable {
    nonisolated var source: Source { get }
    nonisolated func fetch() async throws -> [Article]
}
```

| 어댑터 | 대상 | 방식 |
| --- | --- | --- |
| `RSSFeedAdapter` | 기본값 (대부분의 소스) | FeedKit으로 RSS 2.0 / Atom 파싱. Atom은 `rel="alternate"` 링크 우선, 요약은 `summary` → 없으면 `content`. 요약은 저장 전 `SummaryText`로 정리(300자). JSON Feed·RDF는 미지원 에러 |
| `AnthropicAdapter` | `anthropic` | `/news` 목록에서 slug+날짜 추출 → 최신 50개 중 **직전 결과에 없는 글만** 개별 페이지의 `og:title`/`og:description` 요청 |
| `HuggingFacePapersAdapter` | `hf-papers` | `huggingface.co/api/daily_papers` JSON |

- 소스 추가 = `SourcesRegistry.defaults`에 항목 1개. RSS가 아니면 `makeAdapter(for:previous:)`에 분기 추가.
- `previous`(직전 결과)는 `AppState.articlesBySource`에서 전달. 글마다 추가 요청이 필요한 어댑터가 재사용.

### 4.2 후처리 (`ArticleProcessing.merge`)

fetch 성공 시 소스별로:
1. 직전 결과에 있던 글은 `firstSeenAt`을 이어받음. 구버전 캐시처럼 값이 없으면 `.distantPast` (업데이트 직후 신규 점 오발화 방지).
2. 처음 보는 글은 `firstSeenAt = now`.
3. `effectiveDate` 내림차순 정렬 (같으면 피드 원래 순서 유지).
4. 소스당 **50개**로 자름 (`maxArticlesPerSource`).

### 4.3 새 글 / 읽음

두 표시는 사라지는 기준이 다르다 ("흘끗 보고 대부분은 클릭하지 않는" 사용 패턴 기준).

| 표시 | 의미 | 기준 | 사라지는 시점 |
| --- | --- | --- | --- |
| 메뉴바 빨간 점 | 마지막 오픈 이후 새로 들어온 글이 있음 | `firstSeenAt > lastOpenedAt` | 팝오버를 열 때 |
| 글 앞 파란 점 + 사이드바 개수 | 지난번에 본 이후 새로 온 글 | `firstSeenAt > newMarkerCutoff` | 다음에 팝오버를 열 때 (클릭과 무관) |
| 흐린 제목 | 열어 본 글 | 읽은 기록에 있음 | 기록 지우기 / 기록 정리 시 |

- 발행일 기준이 아닌 이유: 발행 후 늦게 피드에 올라온 글을 놓치지 않기 위함.
- `newMarkerCutoff`: 팝오버를 열 때 직전 `lastOpenedAt`으로 고정 → 열어 둔 동안은 표시 유지.
- **기준선(`sourceBaselineAt`)**: 소스별 첫 수집 시각. 첫 수집분(설치 직후, 소스를 다시 켠 직후)은 새 글로 치지 않음 → 처음 설치하면 표시 없이 시작.
- 판정은 `ArticleProcessing.isNew(_:since:baseline:)`.

### 4.4 읽은 기록

- 글을 열면(`markRead`) 글 스냅샷 + 읽은 시각을 `ReadRecord`로 기록 (최근 읽은 순, 같은 글은 맨 앞으로).
- 보관: 최근 200개 + 현재 피드에 남아 있는 글의 기록 (`ReadHistory.pruned`). 새로고침 후 정리.
- "읽은 글" 탭에서 최근 읽은 순으로 표시. 설정 → 일반 → 기록에서 전체 삭제.
- 기기별 정보라 백업에는 포함하지 않음.

### 4.5 글 목록 상호작용

- **검색**: 목록 위 상시 검색창. 선택한 탭 안에서 제목·소스 이름으로 거름(`ArticleSearch`). 탭을 옮겨도 검색어 유지, 검색 중엔 결과 개수 표시. ⌘F로 포커스, ⓧ로 지움 (Esc는 팝오버 닫기와 헷갈려 미사용).
- **우클릭 메뉴**: 열기 / 링크 복사 / 공유 / 북마크 / 읽음·안 읽음 전환.
- **요약 미리보기**: 마우스를 올리면 행 배경 강조, 0.5초 머물면 행 아래(공간 없으면 위)에 요약 카드.
  별도 창(popover)은 메뉴바 창이 포커스를 잃고 닫힐 수 있어 같은 창 안 overlay로 그림.
  처음 한 번 TipKit 안내, 설정 > 정보에 사용 팁.

### 4.6 팝오버 하단

- 새 버전이 있으면 `vX.Y 사용 가능` (클릭 시 릴리즈 페이지), 그 아래 `Catch IT vX.Y`, `뉴스 업데이트 HH:mm`.
- 피드 갱신은 앱 업데이트와 헷갈리지 않도록 "뉴스 업데이트"로 표기.
- 앱 업데이트 확인: 실행 시 + 자동 새로고침 루프에서 24시간마다.
- 메뉴바 아이콘: `MenuBarExtra` label은 `.overlay`를 무시하므로, 점이 포함된 non-template 이미지로 교체 (아이콘은 그리는 시점 `labelColor`).
- `lastOpenedAt`은 팝오버가 열릴 때(`FeedView` `.task` / `.onAppear`) 갱신.

---

## 5. 에러 / 재시도 정책

| 상황 | 정책 |
| --- | --- |
| 한 소스 fetch 실패 | 해당 소스만 실패 표시, 이전 글은 유지 (부분 성공 허용) |
| 네트워크·파싱 실패 | 즉시 1회 + 1s / 2s / 4s 대기 후 재시도 (최대 4회) |
| HTTP 4xx | 재시도 X, 즉시 실패 |
| 항목 파싱 실패 (URL 누락 등) | 해당 항목만 skip |
| 타임아웃 | 요청당 15초 |
| 새로고침 중복 | 수동 `refresh()`는 진행 중 작업 cancel 후 재시작(generation으로 늦은 결과 폐기). 자동은 `isRefreshing`이면 skip |
| 의도된 cancel | 사용자 에러 표시에서 제외 |

- 사용자 노출: 사이드바 소스 항목 옆 `⚠︎`.

---

## 6. 저장 / 파일 레이아웃

기준 디렉토리: Application Support 아래 `CatchIT/`
(App Sandbox 활성 → 실제 경로는 `~/Library/Containers/com.CatchIT/Data/Library/Application Support/CatchIT/`)

```
CatchIT/
├── bookmarks.json     # [Bookmark]
├── read-history.json  # [ReadRecord] — 읽음 표시 + 읽은 글 탭
└── feed-cache.json    # [Source.ID: [Article]] — 앱 오픈 즉시 표시 + 오프라인 폴백
```

`UserDefaults.standard` (`Preferences`):
- `lastOpenedAt: Date` — 신규 dot 기준
- `refreshIntervalSeconds: Int` — 기본 1800
- `sourceEnabled: [String: Bool]` (JSON) — 사용자가 바꾼 소스 on/off만 저장, 없으면 코드 기본값
- `sourceBaselineAt: [String: Date]` (JSON) — 소스별 첫 수집 시각 (새 글 기준선)

자동 실행은 `SMAppService`(`LaunchAtLogin`)가 시스템 상태로 관리.

---

## 7. Export / Import 스키마

`BackupBundle` (schemaVersion 1):

```json
{
  "schemaVersion": 1,
  "exportedAt": "2026-06-08T10:00:00Z",
  "appVersion": "0.1",
  "bookmarks": [ { "article": { "id": "...", "sourceID": "anthropic", "title": "...", "url": "...", "publishedAt": "...", "summary": null }, "savedAt": "..." } ],
  "sourceEnabled": { "geeknews": true, "openai": false },
  "preferences": { "refreshIntervalSeconds": 1800 }
}
```

**Import 동작** (계산은 `BackupMerge`, 적용·저장은 `AppState.importBundle`)
- 합치기: 북마크는 id 기준 union (`savedAt`이 더 최신인 쪽 채택), `sourceEnabled`는 키별로 import 값 우선, 새로고침 주기는 import 값
- 덮어쓰기: 북마크·소스 설정 전체 교체

---

## 8. 동시성 / 스레딩

- **UI 상태(AppState)**: `@MainActor`.
- **fetch**: `FeedFetcher`(actor)가 `TaskGroup`으로 어댑터 병렬 호출. 어댑터는 `nonisolated`.
- **저장소(BookmarkStore, FeedCache)**: actor로 직렬화, 저장은 `Task.detached(priority: .utility)`.
- **새로고침 트리거**
  - 앱 실행 시 `CatchITApp.init`에서 `bootstrap()` → 캐시·북마크 로드 후 1회 refresh (테스트 호스트 실행 시 생략)
  - 자동: 5분마다 깨어나 `lastRefreshedAt` 기준 `refreshIntervalSeconds` 경과 시 `refreshIfIdle()`
  - 시스템 wake(`NSWorkspace.didWakeNotification`) 시 즉시 같은 검사
  - 수동 새로고침 버튼, 소스 활성화 시

---

## 9. 빌드 / 의존성 / 배포

| 항목 | 선택 |
| --- | --- |
| 프로젝트 구조 | 단일 Xcode 프로젝트 (폴더 동기화 그룹), 앱 + `CatchITTests` |
| 외부 의존성 | `FeedKit` (SPM, 10.10.0 이상 11 미만) — `FeedKit`, `XMLKit` 제품 사용. 실제 버전은 커밋된 `Package.resolved`로 잠금 (업데이트는 Xcode에서 명시적으로) |
| 최소 macOS | 15.0 |
| Swift | Swift 5 모드, Approachable Concurrency, 기본 격리 MainActor |
| 업데이트 확인 | GitHub Releases API (`ICS-Asan/CatchIT`) — 알림만, 자동 설치 X |
| 배포 산출물 | `.dmg` (`dmg-assets/make-dmg.sh`, 경로는 저장소 기준 상대) |
| 코드 서명 | ADP 미가입 → Notarization 없음. 팀 ID는 `Config/Local.xcconfig`(gitignore)에서 지정 |

```bash
# 테스트 (서명 인증서가 없는 맥에서는 CODE_SIGNING_ALLOWED=NO)
xcodebuild -project CatchIT.xcodeproj -scheme CatchIT -destination "platform=macOS" test
```

---

## 10. 테스트

`CatchITTests` (Swift Testing, 앱 호스트). 테스트 호스트 실행 시 `bootstrap()`을 건너뛰므로 테스트 중 네트워크·디스크 쓰기는 일어나지 않음.

- `Article.makeID` 안정성
- `ArticleProcessing` — firstSeenAt 이어받기, 정렬, 상한, dedup
- 어댑터 파싱 — RSS 2.0 / Atom / HF Papers / Anthropic (`StubURLProtocol`로 네트워크 없이, 재사용 시 재요청 없음 검증)
- `BackupMerge`, `UpdateChecker.isNewer`
- `ReadHistory` (기록·정리), 새 글 기준선
- `SummaryText` (HTML 정리·엔티티·길이), `ArticleSearch`

---

## 11. 결정/보류 메모

- **AppState 패턴**: `@Observable` 채택 (최소 macOS 15).
- **HF Papers**: 공식 RSS 대신 `api/daily_papers` JSON 사용.
- **OpenAI**: `openai.com/news/rss.xml` 사용.
- **신규 dot 기준**: 마지막 팝오버 오픈 시각.
- **캐시 우선**: 앱 실행 시 캐시 즉시 로드 → 백그라운드 fetch 후 갱신.

## 12. 미해결 (Tech Open Issues)

- [ ] 사용자 커스텀 RSS URL 추가 (PRD v1.2)
