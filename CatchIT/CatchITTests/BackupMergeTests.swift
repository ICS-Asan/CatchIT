import Foundation
import Testing
@testable import CatchIT

struct BackupMergeTests {
    private func bookmark(_ slug: String, savedAt: TimeInterval) -> Bookmark {
        Bookmark(article: makeArticle(slug), savedAt: Date(timeIntervalSince1970: savedAt))
    }

    @Test func 서로_다른_북마크는_합친다() {
        let result = BackupMerge.bookmarks(existing: [bookmark("a", savedAt: 1)], incoming: [bookmark("b", savedAt: 2)])
        #expect(Set(result.map(\.article.title)) == ["a", "b"])
    }

    @Test func 같은_글이면_savedAt이_최신인_쪽을_쓴다() {
        let newer = BackupMerge.bookmarks(existing: [bookmark("a", savedAt: 1)], incoming: [bookmark("a", savedAt: 5)])
        #expect(newer.count == 1)
        #expect(newer.first?.savedAt == Date(timeIntervalSince1970: 5))

        let older = BackupMerge.bookmarks(existing: [bookmark("a", savedAt: 5)], incoming: [bookmark("a", savedAt: 1)])
        #expect(older.first?.savedAt == Date(timeIntervalSince1970: 5))
    }

    @Test func 결과는_savedAt_내림차순() {
        let result = BackupMerge.bookmarks(
            existing: [bookmark("a", savedAt: 1), bookmark("c", savedAt: 3)],
            incoming: [bookmark("b", savedAt: 2)]
        )
        #expect(result.map(\.article.title) == ["c", "b", "a"])
    }

    @Test func 기존_목록에_중복이_있어도_크래시하지_않는다() {
        let result = BackupMerge.bookmarks(existing: [bookmark("a", savedAt: 1), bookmark("a", savedAt: 2)], incoming: [])
        #expect(result.count == 1)
        #expect(result.first?.savedAt == Date(timeIntervalSince1970: 2))
    }

    @Test func 소스_설정은_가져온_값이_우선() {
        let result = BackupMerge.sourceEnabled(
            existing: ["a": true, "b": true],
            incoming: ["b": false, "c": false]
        )
        #expect(result == ["a": true, "b": false, "c": false])
    }
}

struct UpdateCheckerTests {
    @Test(arguments: [
        ("0.2", "0.1", true),
        ("0.1", "0.1", false),
        ("0.1.1", "0.1", true),
        ("0.1", "0.1.1", false),
        ("1.0", "0.9.9", true),
        ("0.10", "0.9", true),
    ])
    func 버전_비교(remote: String, local: String, expected: Bool) {
        #expect(UpdateChecker.isNewer(remote, than: local) == expected)
    }
}
