import Foundation
import Testing
@testable import CatchIT

@Suite(.serialized)
struct AdapterTests {
    private func source(_ id: String, _ endpoint: String, kind: Source.Kind = .rss) -> Source {
        Source(id: id, name: id, kind: kind, endpoint: URL(string: endpoint)!, isEnabled: true, category: .news)
    }

    // MARK: RSS / Atom

    @Test func RSS2_항목을_파싱한다() async throws {
        let endpoint = "https://feed.test/rss"
        StubURLProtocol.reset([endpoint: .ok("""
        <?xml version="1.0" encoding="UTF-8"?>
        <rss version="2.0"><channel><title>T</title>
          <item><title>첫 글</title><link>https://feed.test/1</link>
            <pubDate>Mon, 07 Dec 2026 09:00:00 +0000</pubDate><description>요약</description></item>
          <item><title>링크 없는 글</title></item>
          <item><title>날짜 없는 글</title><link>https://feed.test/2</link></item>
        </channel></rss>
        """)])
        let adapter = RSSFeedAdapter(source: source("rss", endpoint), session: StubURLProtocol.makeSession())
        let articles = try await adapter.fetch()

        #expect(articles.map(\.title) == ["첫 글", "날짜 없는 글"])
        #expect(articles[0].url.absoluteString == "https://feed.test/1")
        #expect(articles[0].publishedAt != nil)
        #expect(articles[0].summary == "요약")
        #expect(articles[1].publishedAt == nil)
    }

    @Test func Atom_항목은_alternate_링크를_쓴다() async throws {
        let endpoint = "https://feed.test/atom"
        StubURLProtocol.reset([endpoint: .ok("""
        <?xml version="1.0" encoding="utf-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom"><title>T</title>
          <entry><title>Atom 글</title>
            <link rel="self" href="https://feed.test/self"/>
            <link rel="alternate" href="https://feed.test/a"/>
            <summary type="html">&lt;p&gt;Atom &amp;amp; 요약&lt;/p&gt;</summary>
            <updated>2026-12-07T09:00:00Z</updated></entry>
          <entry><title>본문만 있는 글</title>
            <link href="https://feed.test/b"/>
            <content type="html">&lt;p&gt;본문 내용&lt;/p&gt;</content></entry>
        </feed>
        """)])
        let adapter = RSSFeedAdapter(source: source("atom", endpoint), session: StubURLProtocol.makeSession())
        let articles = try await adapter.fetch()

        #expect(articles.count == 2)
        #expect(articles[0].url.absoluteString == "https://feed.test/a")
        #expect(articles[0].publishedAt != nil)
        #expect(articles[0].summary == "Atom & 요약")
        #expect(articles[1].summary == "본문 내용") // summary가 없으면 content 사용
    }

    @Test func HTTP_오류는_FeedFetchError로_던진다() async {
        StubURLProtocol.reset()
        let adapter = RSSFeedAdapter(source: source("rss", "https://feed.test/missing"), session: StubURLProtocol.makeSession())
        await #expect(throws: FeedFetchError.self) { try await adapter.fetch() }
    }

    // MARK: HF Papers

    @Test func HF_Papers_JSON을_파싱한다() async throws {
        let endpoint = "https://hf.test/api/daily_papers"
        StubURLProtocol.reset([endpoint: .ok("""
        [{"title":"Paper A","publishedAt":"2026-12-07T09:00:00.000Z","summary":"S","paper":{"id":"2612.00001"}},
         {"title":"Paper B","publishedAt":"2026-12-06T09:00:00Z","paper":{"id":"2612.00002"}}]
        """)])
        let adapter = HuggingFacePapersAdapter(source: source("hf", endpoint, kind: .htmlScrape), session: StubURLProtocol.makeSession())
        let articles = try await adapter.fetch()

        #expect(articles.map(\.title) == ["Paper A", "Paper B"])
        #expect(articles[0].url.absoluteString == "https://huggingface.co/papers/2612.00001")
        #expect(articles[1].summary == nil)
    }

    // MARK: Anthropic

    private let anthropicList = """
    <html><body>
      <a href="/news/new-post" class="card"><h3>New</h3><time>Dec 8, 2026</time></a>
      <a href="/news/old-post" class="card"><h3>Old</h3><time>Nov 1, 2026</time></a>
    </body></html>
    """

    private func anthropicPage(_ title: String) -> StubURLProtocol.Stub {
        .ok(#"<html><head><meta property="og:title" content="\#(title)"><meta property="og:description" content="Tom&#x27;s &amp; desc"></head></html>"#)
    }

    @Test func Anthropic_목록과_글_페이지에서_Article을_만든다() async throws {
        StubURLProtocol.reset([
            "https://www.anthropic.com/news": .ok(anthropicList),
            "https://www.anthropic.com/news/new-post": anthropicPage("New Post"),
            "https://www.anthropic.com/news/old-post": anthropicPage("Old Post"),
        ])
        let adapter = AnthropicAdapter(
            source: source("anthropic", "https://www.anthropic.com/news", kind: .htmlScrape),
            session: StubURLProtocol.makeSession()
        )
        let articles = try await adapter.fetch()

        #expect(Set(articles.map(\.title)) == ["New Post", "Old Post"])
        #expect(articles.allSatisfy { $0.publishedAt != nil })
        #expect(articles.first?.summary == "Tom's & desc")
    }

    @Test func Anthropic_이미_가져온_글은_다시_요청하지_않는다() async throws {
        StubURLProtocol.reset([
            "https://www.anthropic.com/news": .ok(anthropicList),
            "https://www.anthropic.com/news/new-post": anthropicPage("New Post"),
        ])
        let src = source("anthropic", "https://www.anthropic.com/news", kind: .htmlScrape)
        let oldURL = URL(string: "https://www.anthropic.com/news/old-post")!
        let cached = Article(
            id: Article.makeID(sourceID: src.id, url: oldURL),
            sourceID: src.id, title: "Old Post (cached)", url: oldURL,
            publishedAt: nil, summary: nil, firstSeenAt: Date(timeIntervalSince1970: 1)
        )
        let adapter = AnthropicAdapter(source: src, previous: [cached], session: StubURLProtocol.makeSession())
        let articles = try await adapter.fetch()

        #expect(!StubURLProtocol.requestedURLs.contains(oldURL.absoluteString))
        let reused = try #require(articles.first { $0.url == oldURL })
        #expect(reused.title == "Old Post (cached)")
        #expect(reused.publishedAt != nil) // 목록의 날짜가 반영됨
        #expect(reused.firstSeenAt == Date(timeIntervalSince1970: 1))
    }

    @Test func Anthropic_slug는_최신순으로_상한까지만() {
        let base = Date(timeIntervalSince1970: 0)
        let map = Dictionary(uniqueKeysWithValues: (0..<5).map { ("s\($0)", base.addingTimeInterval(Double($0))) })
        #expect(AnthropicAdapter.recentSlugs(from: map, limit: 3) == ["s4", "s3", "s2"])
    }
}
