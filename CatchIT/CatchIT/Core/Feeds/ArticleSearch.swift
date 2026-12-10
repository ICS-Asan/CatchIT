import Foundation

/// 글 목록 검색: 제목 또는 소스 이름에 검색어가 들어간 글 (대소문자 무시, 한글·영어).
nonisolated enum ArticleSearch {
    static func filter(_ articles: [Article], query: String, sourceName: (Source.ID) -> String) -> [Article] {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return articles }
        return articles.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || sourceName($0.sourceID).localizedCaseInsensitiveContains(query)
        }
    }
}
