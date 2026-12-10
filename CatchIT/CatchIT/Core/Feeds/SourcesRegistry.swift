import Foundation

nonisolated enum SourcesRegistry {
    static let defaults: [Source] = [
        // MARK: News
        Source(
            id: "geeknews",
            name: "GeekNews",
            kind: .rss,
            endpoint: URL(string: "https://news.hada.io/rss/news")!,
            isEnabled: true,
            category: .news
        ),
        Source(
            id: "yozm",
            name: "요즘IT",
            kind: .rss,
            endpoint: URL(string: "https://yozm.wishket.com/magazine/feed/")!,
            isEnabled: true,
            category: .news
        ),
        Source(
            id: "itworld-kr",
            name: "ITWorld Korea",
            kind: .rss,
            endpoint: URL(string: "https://www.itworld.co.kr/rss")!,
            isEnabled: true,
            category: .news
        ),

        // MARK: AI
        Source(
            id: "openai",
            name: "OpenAI",
            kind: .rss,
            endpoint: URL(string: "https://openai.com/news/rss.xml")!,
            isEnabled: true,
            category: .ai
        ),
        Source(
            id: "anthropic",
            name: "Anthropic",
            kind: .htmlScrape,
            endpoint: URL(string: "https://www.anthropic.com/news")!,
            isEnabled: true,
            category: .ai
        ),
        Source(
            id: "hf-papers",
            name: "HF Papers",
            kind: .htmlScrape,
            endpoint: URL(string: "https://huggingface.co/api/daily_papers")!,
            isEnabled: true,
            category: .ai
        ),

        // MARK: Tech Blogs
        Source(
            id: "toss",
            name: "토스",
            kind: .rss,
            endpoint: URL(string: "https://toss.tech/rss.xml")!,
            isEnabled: true,
            category: .techBlog
        ),
        Source(
            id: "woowahan",
            name: "우아한형제들",
            kind: .rss,
            endpoint: URL(string: "https://techblog.woowahan.com/rss/")!,
            isEnabled: true,
            category: .techBlog
        ),
        Source(
            id: "kakao",
            name: "카카오 테크",
            kind: .rss,
            endpoint: URL(string: "https://tech.kakao.com/feed/")!,
            isEnabled: true,
            category: .techBlog
        ),
        Source(
            id: "naver-d2",
            name: "네이버 D2",
            kind: .rss,
            endpoint: URL(string: "https://d2.naver.com/d2.atom")!,
            isEnabled: true,
            category: .techBlog
        ),
        Source(
            id: "line",
            name: "LINE",
            kind: .rss,
            endpoint: URL(string: "https://engineering.linecorp.com/ko/feed/")!,
            isEnabled: true,
            category: .techBlog
        ),
        Source(
            id: "daangn",
            name: "당근",
            kind: .rss,
            endpoint: URL(string: "https://medium.com/feed/daangn")!,
            isEnabled: true,
            category: .techBlog
        )
    ]

    /// Source 1개에 맞는 어댑터 생성. 새 소스 추가 시 여기에 분기 추가.
    /// - Parameter previous: 직전 fetch 결과. 글마다 추가 요청이 필요한 어댑터가 재사용.
    static func makeAdapter(for source: Source, previous: [Article] = []) -> FeedAdapter {
        switch source.id {
        case "anthropic":
            return AnthropicAdapter(source: source, previous: previous)
        case "hf-papers":
            return HuggingFacePapersAdapter(source: source)
        default:
            return RSSFeedAdapter(source: source)
        }
    }

    static func makeAdapters(
        for sources: [Source],
        previous: [Source.ID: [Article]] = [:]
    ) -> [FeedAdapter] {
        sources.map { makeAdapter(for: $0, previous: previous[$0.id] ?? []) }
    }
}
