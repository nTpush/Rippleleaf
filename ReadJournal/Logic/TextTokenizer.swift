import Foundation

struct Token: Identifiable, Hashable {
    let id: String
    let text: String
    let normalized: String
    let range: Range<String.Index>
    let isWord: Bool
    let lookup: LookupResult?
}

/// 将英文段落切成可点击词元，并预查离线词库与词形还原结果。
enum TextTokenizer {
    static func tokenize(_ text: String, db: OfflineDB) -> [Token] {
        var tokens: [Token] = []
        let pattern = try? NSRegularExpression(pattern: "[A-Za-z]+(?:['’][A-Za-z]+)?|[^A-Za-z]+")
        let ns = text as NSString
        let matches = pattern?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? []
        for (i, m) in matches.enumerated() {
            guard let range = Range(m.range, in: text) else { continue }
            let raw = String(text[range])
            let isWord = raw.first?.isLetter ?? false
            let normalized = raw.lowercased()
                .replacingOccurrences(of: "’", with: "'")
                .trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            let lookup = isWord ? db.lookup(normalized) : nil
            tokens.append(Token(id: "\(i)-\(raw)", text: raw, normalized: normalized,
                                range: range, isWord: isWord, lookup: lookup))
        }
        return tokens
    }

    /// 从段落中提取包含目标词的原句作为例句。
    static func exampleSentence(for surface: String, in parts: [ArticlePart]) -> String? {
        let key = surface.lowercased()
        for part in parts {
            let sentences = part.en.split(separator: ". ", omittingEmptySubsequences: false)
            for s in sentences {
                let lower = s.lowercased()
                if lower.contains(key) || lower.contains(key + "s") || lower.contains(key + "ed") {
                    let clean = s.trimmingCharacters(in: .whitespacesAndNewlines)
                    return clean.hasSuffix(".") ? clean : clean + "."
                }
            }
        }
        return nil
    }
}
