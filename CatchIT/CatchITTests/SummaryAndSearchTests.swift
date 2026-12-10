import Foundation
import Testing
@testable import CatchIT

struct SummaryTextTests {
    @Test func HTML_태그를_걷어내고_공백을_정리한다() {
        let raw = "<p>첫 문단<br/>둘째 줄</p>\n\n<p><a href=\"x\">링크</a>   끝</p>"
        #expect(SummaryText.preview(from: raw) == "첫 문단 둘째 줄 링크 끝")
    }

    @Test func 스크립트와_스타일_내용은_버린다() {
        let raw = "<style>p{color:red}</style>본문<script>alert(1)</script>"
        #expect(SummaryText.preview(from: raw) == "본문")
    }

    @Test func 이름과_숫자_엔티티를_디코드한다() {
        #expect(SummaryText.preview(from: "Tom&#39;s &amp; Jerry&#x27;s &lt;3&gt; &quot;hi&quot;&nbsp;!") == "Tom's & Jerry's <3> \"hi\" !")
    }

    @Test func 모르는_엔티티는_그대로_둔다() {
        #expect(SummaryText.preview(from: "a &unknown; b") == "a &unknown; b")
    }

    @Test func 길면_잘라서_말줄임표를_붙인다() {
        let result = SummaryText.preview(from: String(repeating: "가", count: 500), maxLength: 10)
        #expect(result == String(repeating: "가", count: 10) + "…")
    }

    @Test func 비었거나_제목과_같으면_nil() {
        #expect(SummaryText.preview(from: nil) == nil)
        #expect(SummaryText.preview(from: "<p> </p>") == nil)
        #expect(SummaryText.preview(from: "<b>Hello World</b>", title: "hello world") == nil)
    }
}

struct ArticleSearchTests {
    private let articles = [
        makeArticle("Swift-6-출시", source: "toss"),
        makeArticle("LLM-서빙-최적화", source: "kakao"),
        makeArticle("디자인-시스템", source: "anthropic"),
    ]
    private func name(_ id: Source.ID) -> String {
        ["toss": "토스", "kakao": "카카오 테크", "anthropic": "Anthropic"][id] ?? id
    }

    @Test func 검색어가_없으면_전부() {
        #expect(ArticleSearch.filter(articles, query: "  ", sourceName: name).count == 3)
    }

    @Test func 제목에서_대소문자_무시하고_찾는다() {
        #expect(ArticleSearch.filter(articles, query: "llm", sourceName: name).map(\.title) == ["LLM-서빙-최적화"])
        #expect(ArticleSearch.filter(articles, query: "출시", sourceName: name).map(\.title) == ["Swift-6-출시"])
    }

    @Test func 소스_이름으로도_찾는다() {
        #expect(ArticleSearch.filter(articles, query: "카카오", sourceName: name).map(\.title) == ["LLM-서빙-최적화"])
        #expect(ArticleSearch.filter(articles, query: "anthropic", sourceName: name).map(\.title) == ["디자인-시스템"])
    }
}
