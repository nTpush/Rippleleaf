import Foundation

/// 学习记录独立库，与只读离线包分离；仅存本机，不上传。
final class LearningStore {
    let db: SQLiteHandle
    private let dateFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    init() throws {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = support.appendingPathComponent("ReadJournal", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let path = dir.appendingPathComponent("learning.sqlite").path
        self.db = try SQLiteHandle(path: path, readOnly: false)
        try createSchema()
        ensureFirstUseDate()
        migrateReadSemanticsV2()
    }

    /// 已读口径改为「写过自译才算读过」：清理旧版按停留时长误标的已读记录，
    /// 让这些练段重新回到每日轮换；只迁移一次。
    private func migrateReadSemanticsV2() {
        guard stringSetting("read_semantics_v2") != "done" else { return }
        try? db.execute("""
            DELETE FROM read_history
            WHERE article_id NOT IN (SELECT DISTINCT article_id FROM user_translations)
            """)
        setStringSetting("read_semantics_v2", "done")
    }

    /// 首次打开日期只记一次，用于首页「第 N 天」印章；不上传。
    private func ensureFirstUseDate() {
        let key = "first_use_date"
        if stringSetting(key).isEmpty {
            setStringSetting(key, LocalDay.key())
        }
    }

    /// 从首次打开算起的使用天数（当天为第 1 天）。
    func usageDayNumber() -> Int {
        let first = stringSetting("first_use_date", default: LocalDay.key())
        guard let start = LocalDay.date(fromKey: first) else { return 1 }
        let days = LocalDay.calendar.dateComponents([.day],
            from: LocalDay.calendar.startOfDay(for: start),
            to: LocalDay.calendar.startOfDay(for: Date())).day ?? 0
        return max(1, days + 1)
    }

    private func createSchema() throws {
        // sqlite3_prepare_v2 一次只编译第一条语句，必须逐条执行；
        // 否则只有首张表 vocab 会被创建，收藏/已读/待办等表全部缺失。
        let statements = [
            """
            CREATE TABLE IF NOT EXISTS vocab (
                surface TEXT PRIMARY KEY, lemma TEXT NOT NULL, translation TEXT NOT NULL,
                example TEXT, article_id INTEGER, status TEXT NOT NULL, stage INTEGER NOT NULL DEFAULT 0,
                due_date TEXT, added_at TEXT NOT NULL, review_count INTEGER NOT NULL DEFAULT 0,
                custom_definition TEXT
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS todos (
                id INTEGER PRIMARY KEY AUTOINCREMENT, surface TEXT NOT NULL, kind TEXT NOT NULL,
                article_id INTEGER, note TEXT, created_at TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS read_history (
                article_id INTEGER PRIMARY KEY, read_at TEXT NOT NULL, seconds INTEGER NOT NULL DEFAULT 0
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS favorites (
                article_id INTEGER PRIMARY KEY, created_at TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS custom_defs (
                surface TEXT PRIMARY KEY, translation TEXT NOT NULL, created_at TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS settings (
                key TEXT PRIMARY KEY, value TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS decor_offsets (
                page_id TEXT PRIMARY KEY, offset INTEGER NOT NULL DEFAULT 0
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS journals (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                article_id INTEGER NOT NULL, date_key TEXT NOT NULL,
                decor_index INTEGER NOT NULL DEFAULT 0,
                excerpt_words INTEGER NOT NULL DEFAULT 200,
                translation TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL
            )
            """,
            """
            CREATE TABLE IF NOT EXISTS user_translations (
                article_id INTEGER NOT NULL, part_order INTEGER NOT NULL,
                translation TEXT NOT NULL, updated_at TEXT NOT NULL,
                PRIMARY KEY (article_id, part_order)
            )
            """,
            "CREATE INDEX IF NOT EXISTS idx_vocab_due ON vocab(due_date, status)"
        ]
        for sql in statements { try db.execute(sql) }
        // 兼容旧学习库：补上自译快照列
        let columns = db.query("PRAGMA table_info(journals)").compactMap { $0.string("name") }
        if !columns.contains("translation") {
            try db.execute("ALTER TABLE journals ADD COLUMN translation TEXT NOT NULL DEFAULT ''")
        }
    }

    // MARK: - 生词

    func vocabItem(_ surface: String) -> VocabItem? {
        guard let r = db.query("SELECT * FROM vocab WHERE surface=? LIMIT 1", [.text(surface.lowercased())]).first else {
            return nil
        }
        return VocabItem(r)
    }

    func allVocab() -> [VocabItem] {
        db.query("SELECT * FROM vocab ORDER BY added_at DESC, surface").map { VocabItem($0) }
    }

    func dueWords(on dayKey: String = LocalDay.key()) -> [VocabItem] {
        db.query("SELECT * FROM vocab WHERE due_date IS NOT NULL AND due_date<=? ORDER BY due_date, surface",
                 [.text(dayKey)]).map { VocabItem($0) }
    }

    var stats: (new: Int, learning: Int, mastered: Int) {
        let rows = db.query("SELECT status, count(*) AS c FROM vocab GROUP BY status")
        var n = 0, l = 0, m = 0
        for r in rows {
            switch r.string("status") {
            case "新词": n = r.int("c")
            case "学习中": l = r.int("c")
            case "已掌握": m = r.int("c")
            default: break
            }
        }
        return (n, l, m)
    }

    @discardableResult
    func addWord(_ item: VocabItem) -> Bool {
        guard vocabItem(item.surface) == nil else { return false }
        try? db.execute("""
            INSERT INTO vocab(surface, lemma, translation, example, article_id, status, stage, due_date, added_at, review_count, custom_definition)
            VALUES(?,?,?,?,?,?,?,?,?,?,?)
            """, [.text(item.surface), .text(item.lemma), .text(item.translation),
                  item.example.map { .text($0) } ?? .null,
                  item.articleId.map { .int($0) } ?? .null,
                  .text(item.status.rawValue), .int(item.stage),
                  item.dueDate.map { .text($0) } ?? .null,
                  .text(item.addedAt), .int(item.reviewCount),
                  item.customDefinition.map { .text($0) } ?? .null])
        return true
    }

    func updateWord(_ item: VocabItem) {
        try? db.execute("""
            UPDATE vocab SET lemma=?, translation=?, example=?, article_id=?, status=?, stage=?,
            due_date=?, review_count=?, custom_definition=? WHERE surface=?
            """, [.text(item.lemma), .text(item.translation),
                  item.example.map { .text($0) } ?? .null,
                  item.articleId.map { .int($0) } ?? .null,
                  .text(item.status.rawValue), .int(item.stage),
                  item.dueDate.map { .text($0) } ?? .null,
                  .int(item.reviewCount),
                  item.customDefinition.map { .text($0) } ?? .null,
                  .text(item.surface)])
    }

    func removeWord(_ surface: String) {
        try? db.execute("DELETE FROM vocab WHERE surface=?", [.text(surface.lowercased())])
    }

    func filterWords(status: VocabStatus?, keyword: String?, minReviews: Int?, maxReviews: Int?,
                     addedWithinDays: Int?, sort: String, limit: Int) -> [VocabItem] {
        var sql = "SELECT * FROM vocab WHERE 1=1"
        var params: [SQLiteValue] = []
        if let status {
            sql += " AND status=?"; params.append(.text(status.rawValue))
        }
        if let keyword, !keyword.isEmpty {
            sql += " AND (surface LIKE ? OR lemma LIKE ? OR translation LIKE ? OR custom_definition LIKE ?)"
            let p = "%\(keyword)%"
            params += [.text(p), .text(p), .text(p), .text(p)]
        }
        if let minReviews { sql += " AND review_count>=?"; params.append(.int(minReviews)) }
        if let maxReviews { sql += " AND review_count<=?"; params.append(.int(maxReviews)) }
        if let days = addedWithinDays, days > 0 {
            let cut = LocalDay.key(LocalDay.addDays(-days))
            sql += " AND added_at>=?"; params.append(.text(cut))
        }
        switch sort {
        case "freq": sql += " ORDER BY review_count DESC, surface"
        case "alpha": sql += " ORDER BY surface"
        default: sql += " ORDER BY added_at DESC, surface"
        }
        sql += " LIMIT ?"; params.append(.int(limit))
        return db.query(sql, params).map { VocabItem($0) }
    }

    // MARK: - 自定义释义与本机待办

    func customDefinitions() -> [String: String] {
        var out: [String: String] = [:]
        for r in db.query("SELECT surface, translation FROM custom_defs") {
            if let k = r.string("surface"), let v = r.string("translation") { out[k] = v }
        }
        return out
    }

    func setCustomDefinition(_ surface: String, translation: String) {
        let key = surface.lowercased()
        try? db.execute("""
            INSERT INTO custom_defs(surface, translation, created_at) VALUES(?,?,?)
            ON CONFLICT(surface) DO UPDATE SET translation=excluded.translation
            """, [.text(key), .text(translation), .text(nowISO())])
        if var item = vocabItem(key) {
            item.customDefinition = translation
            updateWord(item)
        }
        deleteTodos(for: key)
    }

    func restoreBuiltinDefinition(_ surface: String) {
        let key = surface.lowercased()
        try? db.execute("DELETE FROM custom_defs WHERE surface=?", [.text(key)])
        if var item = vocabItem(key) {
            item.customDefinition = nil
            updateWord(item)
        }
    }

    func todos() -> [TodoItem] {
        db.query("SELECT * FROM todos ORDER BY created_at DESC, id DESC").map { TodoItem($0) }
    }

    @discardableResult
    func addTodo(surface: String, kind: TodoKind, articleID: Int?, note: String?) -> Int {
        let key = surface.lowercased()
        let exists = db.query("SELECT id FROM todos WHERE surface=? AND kind=? LIMIT 1",
                              [.text(key), .text(kind.rawValue)]).first?.int("id")
        if let exists { return exists }
        try? db.execute("INSERT INTO todos(surface, kind, article_id, note, created_at) VALUES(?,?,?,?,?)",
                        [.text(key), .text(kind.rawValue),
                         articleID.map { .int($0) } ?? .null,
                         note.map { .text($0) } ?? .null, .text(nowISO())])
        return db.scalarInt("SELECT last_insert_rowid()")
    }

    func deleteTodo(id: Int) {
        try? db.execute("DELETE FROM todos WHERE id=?", [.int(id)])
    }

    func deleteTodos(for surface: String) {
        try? db.execute("DELETE FROM todos WHERE surface=?", [.text(surface.lowercased())])
    }

    // MARK: - 已读 / 收藏

    func markRead(articleID: Int, seconds: Int = 0) {
        try? db.execute("""
            INSERT INTO read_history(article_id, read_at, seconds) VALUES(?,?,?)
            ON CONFLICT(article_id) DO UPDATE SET seconds=read_history.seconds+excluded.seconds
            """, [.int(articleID), .text(nowISO()), .int(seconds)])
    }

    func isRead(_ articleID: Int) -> Bool {
        db.scalarInt("SELECT count(*) FROM read_history WHERE article_id=?", [.int(articleID)]) > 0
    }

    func readRecords() -> [ReadRecord] {
        db.query("SELECT * FROM read_history ORDER BY read_at DESC").map {
            ReadRecord(articleId: $0.int("article_id"), readAt: $0.string("read_at") ?? "",
                       seconds: $0.int("seconds"))
        }
    }

    func readArticleIDs() -> Set<Int> {
        Set(db.query("SELECT article_id FROM read_history").map { $0.int("article_id") })
    }

    func todayReadCount() -> Int {
        db.scalarInt("SELECT count(*) FROM read_history WHERE substr(read_at,1,10)=?", [.text(LocalDay.key())])
    }

    func toggleFavorite(_ articleID: Int) {
        do {
            if isFavorite(articleID) {
                try db.execute("DELETE FROM favorites WHERE article_id=?", [.int(articleID)])
            } else {
                try db.execute("INSERT INTO favorites(article_id, created_at) VALUES(?,?)",
                               [.int(articleID), .text(nowISO())])
            }
        } catch {
            NSLog("toggleFavorite failed: %@", error.localizedDescription)
        }
    }

    func isFavorite(_ articleID: Int) -> Bool {
        db.scalarInt("SELECT count(*) FROM favorites WHERE article_id=?", [.int(articleID)]) > 0
    }

    func favoriteIDs() -> [Int] {
        db.query("SELECT article_id FROM favorites ORDER BY created_at DESC").map { $0.int("article_id") }
    }

    // MARK: - 手帐集

    /// 今天「读过」的第一篇文章（read_at 最早的一条；保存过自译才算读过）。
    func todayFirstReadArticleID() -> Int? {
        db.query("""
            SELECT article_id FROM read_history
            WHERE substr(read_at,1,10)=? ORDER BY read_at ASC, article_id ASC LIMIT 1
            """, [.text(LocalDay.key())]).first?.int("article_id")
    }

    /// 今天从某篇文章收进生词本的词，取最近的几条。
    func todayVocab(fromArticleID articleID: Int, limit: Int = 3) -> [VocabItem] {
        vocab(fromArticleID: articleID, on: LocalDay.key(), limit: limit)
    }

    /// 指定日期从某篇文章收进生词本的词（手帐集回看旧卡时用当时的日期）。
    func vocab(fromArticleID articleID: Int, on dateKey: String, limit: Int = 3) -> [VocabItem] {
        db.query("""
            SELECT * FROM vocab
            WHERE article_id=? AND substr(added_at,1,10)=?
            ORDER BY added_at DESC, surface LIMIT ?
            """, [.int(articleID), .text(dateKey), .int(limit)]).map { VocabItem($0) }
    }

    func addJournalRecord(articleID: Int, dateKey: String, decorIndex: Int,
                          excerptWords: Int, translation: String = "") {
        try? db.execute("""
            INSERT INTO journals(article_id, date_key, decor_index, excerpt_words, translation, created_at)
            VALUES(?,?,?,?,?,?)
            """, [.int(articleID), .text(dateKey), .int(decorIndex), .int(excerptWords),
                  .text(translation), .text(nowISO())])
    }

    func journalRecords() -> [JournalRecord] {
        db.query("SELECT * FROM journals ORDER BY created_at DESC, id DESC").map {
            JournalRecord(id: $0.int("id"), articleId: $0.int("article_id"),
                          dateKey: $0.string("date_key") ?? "", decorIndex: $0.int("decor_index"),
                          excerptWords: $0.int("excerpt_words"),
                          translation: $0.string("translation") ?? "",
                          createdAt: $0.string("created_at") ?? "")
        }
    }

    func deleteJournalRecord(_ id: Int) {
        try? db.execute("DELETE FROM journals WHERE id=?", [.int(id)])
    }

    // MARK: - 读者自译（逐段，仅存本机）

    func userTranslation(articleID: Int, partOrder: Int) -> String? {
        db.scalarString("""
            SELECT translation FROM user_translations
            WHERE article_id=? AND part_order=? LIMIT 1
            """, [.int(articleID), .int(partOrder)])
    }

    func allUserTranslations() -> [UserTranslation] {
        db.query("SELECT * FROM user_translations ORDER BY updated_at DESC, article_id, part_order").map {
            UserTranslation(articleId: $0.int("article_id"), partOrder: $0.int("part_order"),
                            translation: $0.string("translation") ?? "",
                            updatedAt: $0.string("updated_at") ?? "")
        }
    }

    func userTranslationCount() -> Int {
        db.scalarInt("SELECT count(*) FROM user_translations")
    }

    /// 空译文视为删除，避免留下空白记录。
    func saveUserTranslation(articleID: Int, partOrder: Int, translation: String) {
        let trimmed = translation.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            deleteUserTranslation(articleID: articleID, partOrder: partOrder)
            return
        }
        try? db.execute("""
            INSERT INTO user_translations(article_id, part_order, translation, updated_at)
            VALUES(?,?,?,?)
            ON CONFLICT(article_id, part_order) DO UPDATE SET
                translation=excluded.translation, updated_at=excluded.updated_at
            """, [.int(articleID), .int(partOrder), .text(trimmed), .text(nowISO())])
    }

    func deleteUserTranslation(articleID: Int, partOrder: Int) {
        try? db.execute("DELETE FROM user_translations WHERE article_id=? AND part_order=?",
                        [.int(articleID), .int(partOrder)])
    }

    /// 覆盖某个场景的装饰偏移（手帐集回看时还原当时的贴纸组合）。
    func setDecorOffset(_ offset: Int, for pageID: String) {
        try? db.execute("""
            INSERT INTO decor_offsets(page_id, offset) VALUES(?,?)
            ON CONFLICT(page_id) DO UPDATE SET offset=excluded.offset
            """, [.text(pageID), .int(offset)])
    }

    // MARK: - 设置与轮换状态

    func stringSetting(_ key: String, default defaultValue: String = "") -> String {
        db.scalarString("SELECT value FROM settings WHERE key=?", [.text(key)]) ?? defaultValue
    }

    func setStringSetting(_ key: String, _ value: String) {
        try? db.execute("""
            INSERT INTO settings(key, value) VALUES(?,?)
            ON CONFLICT(key) DO UPDATE SET value=excluded.value
            """, [.text(key), .text(value)])
    }

    func intSetting(_ key: String) -> Int {
        Int(stringSetting(key, default: "0")) ?? 0
    }

    func bumpIntSetting(_ key: String) -> Int {
        let next = intSetting(key) + 1
        setStringSetting(key, "\(next)")
        return next
    }

    func recentShownIDs(for groupID: String) -> Set<Int> {
        let raw = stringSetting("recent_shown_\(groupID)")
        guard let data = raw.data(using: .utf8),
              let arr = try? JSONDecoder().decode([Int].self, from: data) else { return [] }
        return Set(arr)
    }

    func recordShown(ids: [Int], for groupID: String, now: Date = Date()) {
        var recent = recentShownIDs(for: groupID)
        recent.formUnion(ids)
        let trimmed = Array(recent.suffix(30))
        if let data = try? JSONEncoder().encode(trimmed), let s = String(data: data, encoding: .utf8) {
            setStringSetting("recent_shown_\(groupID)", s)
        }
        _ = now
    }

    func decorOffset(for pageID: String) -> Int {
        db.scalarInt("SELECT offset FROM decor_offsets WHERE page_id=?", [.text(pageID)])
    }

    func bumpDecorOffset(for pageID: String) -> Int {
        let next = decorOffset(for: pageID) + 1
        try? db.execute("""
            INSERT INTO decor_offsets(page_id, offset) VALUES(?,?)
            ON CONFLICT(page_id) DO UPDATE SET offset=excluded.offset
            """, [.text(pageID), .int(next)])
        return next
    }

    // MARK: - 导出 / 导入（仅本机文件）

    func exportSnapshot(bundleVersion: String) -> LearningExport {
        LearningExport(schemaVersion: 1, exportedAt: nowISO(), bundleVersion: bundleVersion,
                       vocab: allVocab(), todos: todos(), readHistory: readRecords(),
                       favorites: favoriteIDs(), customDefs: customDefinitions(),
                       settings: allSettings(), decorOffsets: allDecorOffsets(),
                       userTranslations: allUserTranslations())
    }

    func importSnapshot(_ data: Data) throws {
        let snap = try JSONDecoder().decode(LearningExport.self, from: data)
        guard snap.schemaVersion == 1 else {
            throw NSError(domain: "LearningStore", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "不支持的导出格式版本"])
        }
        try db.transaction {
            for table in ["vocab", "todos", "read_history", "favorites", "custom_defs", "settings", "decor_offsets", "user_translations"] {
                try db.execute("DELETE FROM \(table)")
            }
            for item in snap.vocab {
                try db.execute("""
                    INSERT INTO vocab(surface, lemma, translation, example, article_id, status, stage, due_date, added_at, review_count, custom_definition)
                    VALUES(?,?,?,?,?,?,?,?,?,?,?)
                    """, [.text(item.surface), .text(item.lemma), .text(item.translation),
                          item.example.map { .text($0) } ?? .null,
                          item.articleId.map { .int($0) } ?? .null,
                          .text(item.status.rawValue), .int(item.stage),
                          item.dueDate.map { .text($0) } ?? .null,
                          .text(item.addedAt), .int(item.reviewCount),
                          item.customDefinition.map { .text($0) } ?? .null])
            }
            for t in snap.todos {
                try db.execute("INSERT INTO todos(surface, kind, article_id, note, created_at) VALUES(?,?,?,?,?)",
                               [.text(t.surface), .text(t.kind.rawValue),
                                t.articleId.map { .int($0) } ?? .null,
                                t.note.map { .text($0) } ?? .null, .text(t.createdAt)])
            }
            for r in snap.readHistory {
                try db.execute("INSERT INTO read_history(article_id, read_at, seconds) VALUES(?,?,?)",
                               [.int(r.articleId), .text(r.readAt), .int(r.seconds)])
            }
            for id in snap.favorites {
                try db.execute("INSERT INTO favorites(article_id, created_at) VALUES(?,?)", [.int(id), .text(snap.exportedAt)])
            }
            for (k, v) in snap.customDefs {
                try db.execute("INSERT INTO custom_defs(surface, translation, created_at) VALUES(?,?,?)",
                               [.text(k), .text(v), .text(snap.exportedAt)])
            }
            for (k, v) in snap.settings {
                try db.execute("INSERT INTO settings(key, value) VALUES(?,?)", [.text(k), .text(v)])
            }
            for (k, v) in snap.decorOffsets {
                try db.execute("INSERT INTO decor_offsets(page_id, offset) VALUES(?,?)", [.text(k), .int(v)])
            }
            for t in snap.userTranslations {
                try db.execute("""
                    INSERT INTO user_translations(article_id, part_order, translation, updated_at)
                    VALUES(?,?,?,?)
                    """, [.int(t.articleId), .int(t.partOrder), .text(t.translation), .text(t.updatedAt)])
            }
        }
    }

    private func allSettings() -> [String: String] {
        var out: [String: String] = [:]
        for r in db.query("SELECT key, value FROM settings") {
            if let k = r.string("key"), let v = r.string("value") { out[k] = v }
        }
        return out
    }

    private func allDecorOffsets() -> [String: Int] {
        var out: [String: Int] = [:]
        for r in db.query("SELECT page_id, offset FROM decor_offsets") {
            if let k = r.string("page_id") { out[k] = r.int("offset") }
        }
        return out
    }

    private func nowISO() -> String { dateFormatter.string(from: Date()) }
}

extension VocabItem {
    init(_ r: [String: SQLiteValue]) {
        surface = r.string("surface") ?? ""
        lemma = r.string("lemma") ?? surface
        translation = r.string("translation") ?? ""
        example = r.string("example")
        articleId = r.int("article_id")
        status = VocabStatus(rawValue: r.string("status") ?? "") ?? .new
        stage = r.int("stage")
        dueDate = r.string("due_date")
        addedAt = r.string("added_at") ?? LocalDay.key()
        reviewCount = r.int("review_count")
        customDefinition = r.string("custom_definition")
    }
}

extension TodoItem {
    init(_ r: [String: SQLiteValue]) {
        id = r.int("id")
        surface = r.string("surface") ?? ""
        kind = TodoKind(rawValue: r.string("kind") ?? "") ?? .missingDefinition
        articleId = r.int("article_id")
        note = r.string("note")
        createdAt = r.string("created_at") ?? ""
    }
}
