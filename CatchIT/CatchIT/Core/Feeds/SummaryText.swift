import Foundation

/// RSS/Atom 요약(HTML이 섞인 문자열)을 미리보기용 평문으로 정리.
nonisolated enum SummaryText {
    static let maxLength = 300

    /// HTML 태그 제거 → 엔티티 디코드 → 공백 정리 → 길이 제한.
    /// 결과가 비었거나 제목과 같으면 nil (보여줄 가치 없음).
    static func preview(from raw: String?, title: String? = nil, maxLength: Int = maxLength) -> String? {
        guard let raw, !raw.isEmpty else { return nil }

        var text = raw.replacingOccurrences(of: #"<(script|style)[^>]*>[\s\S]*?</\1>"#, with: " ", options: [.regularExpression, .caseInsensitive])
        // 태그는 공백으로 바꿔 앞뒤 단어가 붙지 않게 함 (공백은 아래에서 하나로 합침).
        text = text.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        text = decodeEntities(text)
        text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { return nil }
        if let title, text.caseInsensitiveCompare(title.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame {
            return nil
        }
        if text.count > maxLength {
            text = String(text.prefix(maxLength)).trimmingCharacters(in: .whitespaces) + "…"
        }
        return text
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ",
        "hellip": "…", "mdash": "—", "ndash": "–", "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”",
    ]

    /// `&amp;` 같은 이름 엔티티와 `&#39;` / `&#x27;` 숫자 엔티티 디코드.
    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        guard let regex = try? NSRegularExpression(pattern: #"&(#[0-9]+|#[xX][0-9a-fA-F]+|[a-zA-Z]+);"#) else { return text }
        var result = ""
        var cursor = text.startIndex
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(match.range, in: text), let bodyRange = Range(match.range(at: 1), in: text) else { continue }
            result += text[cursor..<whole.lowerBound]
            let body = String(text[bodyRange])
            if let decoded = decode(entity: body) {
                result += decoded
            } else {
                result += text[whole]
            }
            cursor = whole.upperBound
        }
        result += text[cursor...]
        return result
    }

    private static func decode(entity body: String) -> String? {
        if body.hasPrefix("#x") || body.hasPrefix("#X") {
            return UInt32(body.dropFirst(2), radix: 16).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        if body.hasPrefix("#") {
            return UInt32(body.dropFirst()).flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return namedEntities[body.lowercased()]
    }
}
