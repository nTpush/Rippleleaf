import Foundation

/// 只读离线练习包访问层。全部查询在本地，0 网络请求。
///
/// 数据形态：独立英文练段（20–120 词），无章节目录、无段落顺序、无整章拼接能力。
/// 每段即一个自足的自译练习；source 仅为出处署名，不提供按章连读。
final class OfflineDB {
    let db: SQLiteHandle
    let bundleVersion: String

    init() throws {
        guard let url = Bundle.main.url(forResource: "reading_offline", withExtension: "sqlite") else {
            throw NSError(domain: "OfflineDB", code: 404,
                          userInfo: [NSLocalizedDescriptionKey: "未找到 reading_offline.sqlite"])
        }
        self.db = try SQLiteHandle(path: url.path, readOnly: true)
        self.bundleVersion = db.scalarString("SELECT value FROM config WHERE key='articlecount'") ?? "v1.0"
    }

    // MARK: - 查词（ECDICT 单词级释义，仅离线词面；不提供整段参考译文）

    func lookup(_ surface: String) -> LookupResult? {
        let raw = surface.lowercased().replacingOccurrences(of: "’", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let key = raw.trimmingCharacters(in: CharacterSet(charactersIn: "'"))
        guard !key.isEmpty else { return nil }
        if let r = db.query("""
            SELECT d.word, d.phonetic, d.definition, d.translation, d.bnc, d.frq, d.tag
            FROM dict_forms f JOIN dict_entries d ON d.word=f.word
            WHERE f.surface=? LIMIT 1
            """, [.text(key)]).first {
            let lemma = r.string("word") ?? key
            let zh = DictionaryText.clean(r.string("translation"))
            return LookupResult(
                surface: key,
                lemma: lemma,
                translation: zh,
                matchType: "dict_exact",
                hasZh: !zh.isEmpty,
                phonetic: r.string("phonetic") ?? "",
                definition: DictionaryText.clean(r.string("definition")),
                bnc: r.int("bnc"),
                frq: r.int("frq"),
                tag: r.string("tag") ?? ""
            )
        }
        // 兼容旧词形索引
        let fallbackKey = key.trimmingCharacters(in: .letters.inverted)
        guard !fallbackKey.isEmpty else { return nil }
        let rows = db.query(
            "SELECT surface, lemma, translation, match_type, has_zh FROM lemma_index WHERE surface=? LIMIT 1",
            [.text(fallbackKey)]
        )
        guard let r = rows.first else { return nil }
        return LookupResult(
            surface: fallbackKey,
            lemma: r.string("lemma") ?? fallbackKey,
            translation: "",
            matchType: r.string("match_type") ?? "dict_exact",
            hasZh: false
        )
    }

    // MARK: - 练段

    func article(id: Int) -> Article? {
        guard let r = db.query("SELECT * FROM exercises WHERE id=? LIMIT 1", [.int(id)]).first else { return nil }
        return Article(r)
    }

    func articles(ids: [Int]) -> [Article] {
        guard !ids.isEmpty else { return [] }
        let placeholders = Array(repeating: "?", count: ids.count).joined(separator: ",")
        let rows = db.query("SELECT * FROM exercises WHERE id IN (\(placeholders))", ids.map { .int($0) })
        let mapped = rows.map { Article($0) }
        let order = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($0.element, $0.offset) })
        return mapped.sorted { (order[$0.id] ?? 999) < (order[$1.id] ?? 999) }
    }

    func articles(minWords: Int, maxWords: Int?, tag: String? = nil, sort: String = "id") -> [Article] {
        var sql = "SELECT * FROM exercises WHERE token_count>=?"
        var params: [SQLiteValue] = [.int(minWords)]
        if let maxWords { sql += " AND token_count<=?"; params.append(.int(maxWords)) }
        if let tag, !tag.isEmpty { sql += " AND source=?"; params.append(.text(tag)) }
        switch sort {
        case "word_count_desc": sql += " ORDER BY token_count DESC, id"
        case "word_count_asc": sql += " ORDER BY token_count ASC, id"
        default: sql += " ORDER BY id"
        }
        return db.query(sql, params).map { Article($0) }
    }

    /// 出处书名列表，只用于筛选练段，不提供按书/按章连读。
    func allTags() -> [String] {
        db.query("SELECT source FROM exercises WHERE source IS NOT NULL AND source!='' GROUP BY source ORDER BY count(*) DESC")
            .compactMap { $0.string("source") }
    }

    /// 取单个练段；order 恒为 0，不存在章内顺序。
    func parts(articleID: Int) -> [ArticlePart] {
        db.query("SELECT * FROM exercises WHERE id=? LIMIT 1", [.int(articleID)])
            .map { ArticlePart($0) }
    }

    // MARK: - 全文检索（FTS5 英文）

    func search(keyword: String, chinese: Bool) -> [SearchHit] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard q.count >= 1, !chinese else { return [] }
        let escaped = q.replacingOccurrences(of: "\"", with: "")
        let match = "\"\(escaped)\"*"
        let rows = db.query("""
            SELECT e.id, e.title, e.text
            FROM fts_exercises f JOIN exercises e ON e.id=f.rowid
            WHERE fts_exercises MATCH ? LIMIT 40
            """, [.text(match)])
        return rows.map { r in
            SearchHit(id: r.int("id"), articleId: r.int("id"),
                      articleTitle: r.string("title") ?? "", partOrder: 0,
                      partEn: r.string("text") ?? "", partZn: nil,
                      keyword: q, isChinese: false)
        }
    }

    /// 练段库不含中文对照，无每日中英一句。
    func dailyQuote(dayKey: String) -> (en: String, zh: String?)? { nil }

    func totalArticleCount() -> Int { db.scalarInt("SELECT count(*) FROM exercises") }
    func totalDictionaryCount() -> Int {
        db.scalarInt("SELECT count(*) FROM dict_entries")
    }
}

// MARK: - 行映射

extension Article {
    init(_ r: [String: SQLiteValue]) {
        id = r.int("id")
        title = r.string("title") ?? "练段 \(r.int("id"))"
        titleEn = nil
        titleZn = nil
        tag = r.string("source")
        wordCount = r.int("token_count")
        classId = nil
    }
}

extension ArticlePart {
    init(_ r: [String: SQLiteValue]) {
        id = r.int("id")
        articleId = r.int("id")
        order = 0
        en = r.string("text") ?? ""
        zn = nil
        hasZh = false
        tokenCount = r.int("token_count")
    }
}
