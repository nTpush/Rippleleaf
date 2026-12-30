import Foundation

// MARK: - 离线包模型

struct Article: Identifiable, Hashable, Codable {
    let id: Int
    let title: String
    let titleEn: String?
    let titleZn: String?
    let tag: String?
    let wordCount: Int
    let classId: Int?
}

struct ArticlePart: Identifiable, Hashable {
    let id: Int
    let articleId: Int
    let order: Int
    let en: String
    let zn: String?
    let hasZh: Bool
    let tokenCount: Int
}

struct ArticleWord: Hashable {
    let surface: String
    let lemma: String
    let freq: Int
    let translated: Bool
}

struct LookupResult: Hashable {
    let surface: String
    let lemma: String
    let translation: String
    let matchType: String
    let hasZh: Bool
    var phonetic: String = ""
    var definition: String = ""
    var bnc: Int = 0
    var frq: Int = 0
    var tag: String = ""

    var isExact: Bool { matchType == "dict_exact" }
    var isLemmaForm: Bool { surface.lowercased() != lemma.lowercased() }
}

struct SearchHit: Identifiable, Hashable {
    let id: Int
    let articleId: Int
    let articleTitle: String
    let partOrder: Int
    let partEn: String
    let partZn: String?
    let keyword: String
    let isChinese: Bool
}

/// ECDICT 释义文本格式化：源库的 translation / definition 用字面 "\n" 分行，
/// 直接显示会看到反斜杠字符；展示前统一转成真实换行并清理空白。
enum DictionaryText {
    static func clean(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return "" }
        let normalized = raw.replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\r\\n", with: "\n")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        return normalized.split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }

    /// 列表等单行场景：把分行拼成「 · 」分隔。
    static func inline(_ raw: String?) -> String {
        clean(raw).replacingOccurrences(of: "\n", with: " · ")
    }
}

// MARK: - 学习记录模型

enum VocabStatus: String, Codable, CaseIterable {
    case new = "新词"
    case learning = "学习中"
    case mastered = "已掌握"
}

enum ReviewChoice: String, Codable {
    case remember
    case fuzzy
    case unknown
}

struct VocabItem: Identifiable, Hashable, Codable {
    var surface: String
    var lemma: String
    var translation: String
    var example: String?
    var articleId: Int?
    var status: VocabStatus
    var stage: Int
    var dueDate: String?      // yyyy-MM-dd，本地日历日；已掌握且非抽检时为 nil
    var addedAt: String
    var reviewCount: Int
    var customDefinition: String?

    var id: String { surface.lowercased() }
    var displayTranslation: String {
        if let custom = customDefinition, !custom.isEmpty { return DictionaryText.clean(custom) }
        return DictionaryText.clean(translation)
    }
    var progressText: String {
        switch status {
        case .new: return "新词 · 待首次复习"
        case .mastered: return "已掌握"
        case .learning:
            let days = SRSEngine.intervals[min(max(stage, 0), SRSEngine.intervals.count - 1)]
            return "下次 \(days) 天后复习"
        }
    }
}

enum TodoKind: String, Codable {
    case missingDefinition = "待补释义"
    case wrongDefinition = "释义有误"
}

struct TodoItem: Identifiable, Hashable, Codable {
    var id: Int
    var surface: String
    var kind: TodoKind
    var articleId: Int?
    var note: String?
    var createdAt: String
}

struct ReadRecord: Identifiable, Hashable, Codable {
    var articleId: Int
    var readAt: String
    var seconds: Int
    var id: Int { articleId }
}

/// 手帐集记录：每张小卡对应一次「今日手帐」生成。
struct JournalRecord: Identifiable, Hashable, Codable {
    var id: Int
    var articleId: Int
    var dateKey: String       // yyyy-MM-dd，生成当天的本地日历日
    var decorIndex: Int       // 当时的贴纸组合偏移，回看时还原
    var excerptWords: Int     // 摘录词数上限（默认 200）
    var translation: String?  // 生成当时的读者自译快照，手帐集回看时保持一致
    var createdAt: String
}

/// 读者自己写的段落译文：只保存在本机 learning.sqlite，不随离线包分发。
struct UserTranslation: Identifiable, Hashable, Codable {
    var articleId: Int
    var partOrder: Int
    var translation: String
    var updatedAt: String
    var id: String { "\(articleId)-\(partOrder)" }
}

struct LearningExport: Codable {
    let schemaVersion: Int
    let exportedAt: String
    let bundleVersion: String
    var vocab: [VocabItem]
    var todos: [TodoItem]
    var readHistory: [ReadRecord]
    var favorites: [Int]
    var customDefs: [String: String]
    var settings: [String: String]
    var decorOffsets: [String: Int]
    var userTranslations: [UserTranslation] = []

    enum CodingKeys: String, CodingKey {
        case schemaVersion, exportedAt, bundleVersion, vocab, todos, readHistory,
             favorites, customDefs, settings, decorOffsets, userTranslations
    }

    init(schemaVersion: Int, exportedAt: String, bundleVersion: String,
         vocab: [VocabItem], todos: [TodoItem], readHistory: [ReadRecord],
         favorites: [Int], customDefs: [String: String], settings: [String: String],
         decorOffsets: [String: Int], userTranslations: [UserTranslation] = []) {
        self.schemaVersion = schemaVersion
        self.exportedAt = exportedAt
        self.bundleVersion = bundleVersion
        self.vocab = vocab
        self.todos = todos
        self.readHistory = readHistory
        self.favorites = favorites
        self.customDefs = customDefs
        self.settings = settings
        self.decorOffsets = decorOffsets
        self.userTranslations = userTranslations
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        exportedAt = try c.decode(String.self, forKey: .exportedAt)
        bundleVersion = try c.decode(String.self, forKey: .bundleVersion)
        vocab = try c.decode([VocabItem].self, forKey: .vocab)
        todos = try c.decode([TodoItem].self, forKey: .todos)
        readHistory = try c.decode([ReadRecord].self, forKey: .readHistory)
        favorites = try c.decode([Int].self, forKey: .favorites)
        customDefs = try c.decode([String: String].self, forKey: .customDefs)
        settings = try c.decode([String: String].self, forKey: .settings)
        decorOffsets = try c.decode([String: Int].self, forKey: .decorOffsets)
        userTranslations = try c.decodeIfPresent([UserTranslation].self, forKey: .userTranslations) ?? []
    }
}

// MARK: - 装饰索引

struct AssetItem: Codable {
    let name: String
    let usage: String?
    let file: String
    let size: [Int]?
}

struct AssetGroup: Codable {
    let title: String?
    let count: Int?
    let items: [AssetItem]
}

struct AssetIndex: Codable {
    let total: Int?
    let groups: [String: AssetGroup]
    let stateFaceMap: [String: String]?
    let objectSceneMap: [String: String]?
    let recommendedMascot: String?

    enum CodingKeys: String, CodingKey {
        case total, groups
        case stateFaceMap = "state_face_map"
        case objectSceneMap = "object_scene_map"
        case recommendedMascot = "recommended_mascot"
    }
}
