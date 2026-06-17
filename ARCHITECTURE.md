# Catch IT — Architecture

> 경량 TRD. PRD([PRD.md](./PRD.md))의 "무엇을/왜"에 대한 "어떻게".

- **문서 버전**: v0.1
- **작성일**: 2026-06-08

---

## 1. 전체 구조

```
┌──────────────────────────────────────────┐
│           CatchITApp (MenuBarExtra)      │
│  ┌────────────────────────────────────┐  │
│  │  AppState (@MainActor / Observable)│  │
│  └────────────────────────────────────┘  │
└──────────────┬───────────────────────────┘
               │
        ┌──────┴────────────────────────────┐
        │                                   │
   ┌────▼─────┐                       ┌─────▼─────┐
   │ Features │                       │   Core    │
   │  - Feed  │                       │  Services │
   │  - Side  │  ───── 호출 ─────►   │  Models   │
   │  - Set.  │                       │  Storage  │
   └──────────┘                       │  Sync     │
                                      └─────┬─────┘
                                            │
                                  ┌─────────┴────────┐
                                  ▼                  ▼
                          [ Local Files ]      [ Network ]
                          UserDefaults         RSS / HTML
                          ~/Library/AppSupp.
```

- **단방향 의존**: Features → Core. Core는 SwiftUI 미의존 (순수 Swift, 테스트 용이).
- **AppState**: 앱 전역 단일 진실. Feed 새로고침 결과·북마크·소스 목록을 보유.

---

## 2. 디렉토리 / 모듈 레이아웃

```
CatchIT/
├── App/
│   ├── CatchITApp.swift          # @main, MenuBarExtra scene
│   └── AppState.swift            # @Observable, 전역 상태
├── Features/
│   ├── Feed/
│   │   ├── FeedView.swift        # 사이드바 + 콘텐츠 컨테이너
│   │   ├── SidebarView.swift     # All / 소스 / Saved 탭
│   │   ├── ArticleListView.swift
│   │   ├── ArticleRow.swift      # 제목 + 메타 + ★ 토글
│   │   └── FeedViewModel.swift
│   ├── MenuBar/
│   │   └── MenuBarIcon.swift     # dot indicator 로직
│   └── Settings/
│       ├── SettingsScene.swift   # 별도 Window
│       ├── GeneralTab.swift
│       ├── SourcesTab.swift
│       └── BackupTab.swift       # Export / Import
├── Core/
│   ├── Models/
│   │   ├── Article.swift
│   │   ├── Source.swift
│   │   └── Bookmark.swift
│   ├── Feeds/
│   │   ├── FeedAdapter.swift     # protocol
│   │   ├── FeedFetcher.swift     # 오케스트레이션
│   │   ├── RSSParser.swift       # FeedKit 래퍼
│   │   ├── adapters/
│   │   │   ├── GeekNewsAdapter.swift
│   │   │   ├── AnthropicAdapter.swift
│   │   │   ├── OpenAIAdapter.swift
│   │   │   └── HuggingFacePapersAdapter.swift
│   ├── Storage/
│   │   ├── BookmarkStore.swift   # JSON 영속화
│   │   ├── FeedCache.swift       # 캐시된 피드 JSON
│   │   └── Preferences.swift     # UserDefaults 래퍼
│   └── Backup/
│       ├── BackupBundle.swift    # Codable 스키마
│       ├── ExportService.swift
│       └── ImportService.swift
└── Resources/
    └── Assets.xcassets
```

---

## 3. 데이터 모델

```swift
// Core/Models/Source.swift
struct Source: Identifiable, Hashable, Codable {
    let id: String          // "geeknews", "anthropic", ...
    let name: String        // 사용자 표기명 ("GeekNews")
    let kind: Kind
    let endpoint: URL
    var isEnabled: Bool

    enum Kind: String, Codable { case rss, htmlScrape }
}

// Core/Models/Article.swift
struct Article: Identifiable, Hashable, Codable {
    let id: String          // 안정 식별자 = sha256(sourceID + url)
    let sourceID: Source.ID
    let title: String
    let url: URL
    let publishedAt: Date
    let summary: String?    // RSS description 발췌
}

// Core/Models/Bookmark.swift
struct Bookmark: Identifiable, Codable, Hashable {
    var id: Article.ID      // article.id
    let article: Article    // 스냅샷 보존 (원본 변경에도 안전)
    let savedAt: Date
}
```

**식별자 규칙**: `Article.id = sha256("\(sourceID)|\(url.absoluteString)")`
- RSS의 `<guid>`는 소스마다 존재 여부·형식이 들쭉날쭉 → URL 기반이 가장 안정적.
- 동일 글이 두 번 fetch되어도 id가 같아 dedup 자연 처리.

---

## 4. RSS 어댑터 프로토콜

```swift
protocol FeedAdapter {
    var source: Source { get }
    func fetch() async throws -> [Article]
}
```

- 각 소스는 자기 식의 파싱 로직을 적용 (RSS / Atom / HTML 스크랩).
- `FeedFetcher`가 모든 어댑터를 병렬 호출 (`async let` or `TaskGroup`).
- 어댑터 추가 = `FeedAdapter` 구현 1개 + `AppState`에 등록 1줄.

**기본 RSS 어댑터** (대부분의 소스에 재사용):

```swift
struct GenericRSSAdapter: FeedAdapter {
    let source: Source
    private let session: URLSession

    func fetch() async throws -> [Article] {
        let (data, _) = try await session.data(from: source.endpoint)
        let feed = try RSSParser.parse(data: data)
        return feed.items.compactMap { item in
            guard let url = item.link.flatMap(URL.init) else { return nil }
            return Article(
                id: Article.makeID(sourceID: source.id, url: url),
                sourceID: source.id,
                title: item.title ?? "(untitled)",
                url: url,
                publishedAt: item.pubDate ?? Date(),
                summary: item.description
            )
        }
    }
}
```

- HF Papers처럼 RSS가 없거나 불안정한 경우만 별도 어댑터 작성.

---

## 5. 에러 / 재시도 정책

| 상황 | 정책 |
| --- | --- |
| 한 소스 fetch 실패 | 해당 소스만 실패 표시, 다른 소스는 정상 진행 (부분 성공 허용) |
| 네트워크 실패 | 지수 백오프 3회 (1s / 2s / 4s) 후 포기 |
| 항목 파싱 실패 (URL 누락 등) | 해당 항목만 skip, log만 남김 |
| HTTP 4xx/5xx | 재시도 X (서버 또는 엔드포인트 문제) |
| 타임아웃 | 15초 timeout, 재시도 정책 따라감 |
| 캐시 폴백 | fetch 전체 실패 시 마지막 캐시된 피드를 그대로 표시 + "오프라인" 표시 |

- 사용자 노출: 사이드바 소스 항목 옆에 `⚠︎` 아이콘 + 호버 시 마지막 에러 메시지.

---

## 6. 저장 / 파일 레이아웃

기준 디렉토리: `~/Library/Application Support/CatchIT/`

```
~/Library/Application Support/CatchIT/
├── bookmarks.json         # 북마크 전체 (Bookmark 배열)
├── feed-cache.json        # 최근 fetch 결과 (오프라인 폴백 + 빠른 기동)
└── logs/                  # 향후 진단용 (MVP에서 비워둠)
```

`UserDefaults` (suite: `com.<owner>.catchit`):
- `lastOpenedAt: Date`         — 신규 dot 인디케이터 기준
- `refreshIntervalSeconds: Int` — 기본 1800
- `sources: [Source]`          — on/off 상태 포함
- `launchAtLogin: Bool`

> 북마크가 UserDefaults 대신 JSON 파일인 이유: 향후 개수가 늘었을 때(수백~수천 건) 부분 변경 비용을 낮추고, Export/Import 시 같은 포맷을 그대로 재사용하기 위함.

---

## 7. Export / Import 스키마

`backup-bundle.json` 포맷:

```json
{
  "schemaVersion": 1,
  "exportedAt": "2026-06-08T10:00:00Z",
  "appVersion": "0.1.0",
  "bookmarks": [
    {
      "id": "...",
      "article": { "id": "...", "sourceID": "anthropic", "title": "...", "url": "...", "publishedAt": "...", "summary": null },
      "savedAt": "..."
    }
  ],
  "sources": [
    { "id": "geeknews", "name": "GeekNews", "kind": "rss", "endpoint": "...", "isEnabled": true }
  ],
  "preferences": {
    "refreshIntervalSeconds": 1800
  }
}
```

**Import 동작**
- 다이얼로그에서 합치기 / 덮어쓰기 선택
- 합치기: bookmark는 id 기준 union (savedAt이 더 최신인 쪽 채택), sources는 id 기준 새 항목만 추가, preferences는 import 값 우선
- 덮어쓰기: 전체 교체
- `schemaVersion` 미스매치 시: 같은 major면 마이그레이션 시도, 다르면 거부 + 사용자 안내

---

## 8. 동시성 / 스레딩

- **UI 상태(AppState)**: `@MainActor`로 격리.
- **fetch / 파싱 / 디스크 I/O**: `Task.detached` 또는 `nonisolated` async 함수.
- **저장소(BookmarkStore, FeedCache)**: 자체 actor로 직렬화 → 동시 쓰기 race condition 방지.
- 새로고침 트리거:
  - 앱 시작 시 1회
  - `Timer.publish` (또는 `Task.sleep` 루프) — `refreshIntervalSeconds` 기준
  - 수동 새로고침 버튼

---

## 9. 빌드 / 의존성

| 항목 | 선택 |
| --- | --- |
| 프로젝트 구조 | 단일 Xcode 프로젝트 (모듈 분리 없음, MVP라 SPM 패키지화 생략) |
| 의존성 관리 | Swift Package Manager |
| 외부 의존성 | `FeedKit` (RSS/Atom 파싱) — MIT, 안정적 |
| 최소 macOS | 14 Sonoma (잠정, 빌드 검증 후 확정) |
| Swift 버전 | Swift 5.9+ |
| 배포 산출물 | `.app` 압축한 `.zip` (.dmg는 후속 검토) |
| 코드 서명 | 없음 (무료 Apple ID, ADP 미가입) |

---

## 10. 결정/보류 메모

- **AppState 패턴**: `ObservableObject` vs `@Observable` (iOS 17/macOS 14 매크로). 최소 OS가 14 이상이면 `@Observable` 채택.
- **로그 시스템**: MVP에서는 `OSLog` (subsystem = bundle id, category = 컴포넌트명). 별도 로그 모듈 미도입.
- **테스트**: MVP에서 단위 테스트는 (a) `Article.makeID` 안정성, (b) 각 어댑터 fixture 파싱, (c) Backup 머지 로직만. UI 테스트 X.
- **국제화**: 코드에는 `String(localized:)`를 쓰되 한국어 .strings만 우선 제공 → 차후 영어 추가 시 마찰 최소화.

---

## 11. 미해결 (Tech Open Issues)

- [ ] Hugging Face Daily Papers의 안정적 데이터 경로 — 공식 RSS 확인, 없으면 HTML 파싱 적용
- [ ] OpenAI Blog RSS 엔드포인트 실측 (공식/비공식 변경 잦음)
- [ ] `FeedKit` 라이선스/유지보수 상태 재확인 (선택지: `XMLCoder` 기반 자체 파서)
- [ ] 신규 dot 트리거를 "마지막 팝오버 오픈 시각" 기준으로 할지 "마지막 사이드바 탭 클릭 시각"으로 할지
- [ ] AppState의 캐시 vs 실시간 fetch 우선순위 (앱 켜자마자 캐시 표시 → 백그라운드 fetch 후 갱신이 기본)
