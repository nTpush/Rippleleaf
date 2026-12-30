import Foundation

/// 每日自译练习计划：本地日历日确定性生成，不联网、不重复、不依赖服务器。
/// 内容全部是 20–120 词的独立练段，无章节顺序、无整章连读。
/// 每组 3 份：单段练 1 段、双段练 2 段、三段练 3 段；译文由读者自己写并保存在本机。
struct ReadingPlan: Identifiable, Hashable {
    enum Kind: String { case instant, day1, day3 }

    let id: String
    let kind: Kind
    let title: String
    let detail: String
    let book: String
    let articleID: Int
    let articleTitle: String
    /// 首页卡片预览：首段英文前 6 个词，超出用省略号。
    let preview: String
    /// 练段 ID → 0...0（每个 key 是一段独立练习，不存在段内顺序）。
    let allowedParts: [Int: ClosedRange<Int>]
    let words: Int
    let partCount: Int
}

enum ReadingPlanEngine {
    static let itemsPerPlan = 3

    private static var cacheKey: String = ""
    private static var cached: [ReadingPlan] = []

    static func plans(db: OfflineDB, dayKey: String = LocalDay.key(),
                      manualOffset: Int = 0) -> [ReadingPlan] {
        let key = "\(db.bundleVersion)|\(dayKey)|\(manualOffset)"
        if cacheKey == key { return cached }
        var result: [ReadingPlan] = []
        result.append(contentsOf: instant(db: db, dayKey: dayKey, manualOffset: manualOffset))
        result.append(contentsOf: day1(db: db, dayKey: dayKey))
        result.append(contentsOf: day3(db: db, dayKey: dayKey))
        cacheKey = key
        cached = result
        return result
    }

    /// 按计划类型分组，保持 单段练 / 双段练 / 三段练 顺序。
    static func grouped(_ plans: [ReadingPlan]) -> [(kind: ReadingPlan.Kind,
                                                     title: String,
                                                     subtitle: String,
                                                     plans: [ReadingPlan])] {
        let meta: [(ReadingPlan.Kind, String, String)] = [
            (.instant, "单段练", "一段自译 · 随翻随练"),
            (.day1, "双段练", "两段自译 · 轻练"),
            (.day3, "三段练", "三段自译 · 精练")
        ]
        return meta.map { kind, title, subtitle in
            (kind, title, subtitle, plans.filter { $0.kind == kind })
        }.filter { !$0.plans.isEmpty }
    }

    private static func pool(_ db: OfflineDB) -> [Article] {
        db.articles(minWords: 20, maxWords: 120)
    }

    private static func makePlan(db: OfflineDB, id: String, kind: ReadingPlan.Kind,
                                 title: String, items: [Article], slot: Int) -> ReadingPlan {
        let words = items.reduce(0) { $0 + $1.wordCount }
        let map = Dictionary(uniqueKeysWithValues: items.map { ($0.id, 0...0) })
        let firstText = items.first.flatMap { db.parts(articleID: $0.id).first?.en } ?? ""
        return ReadingPlan(
            id: "\(id)-\(slot)",
            kind: kind,
            title: title,
            detail: "\(items.count) 段 · 约 \(words) 词",
            book: items.first?.tag ?? "练段",
            articleID: items.first?.id ?? 0,
            articleTitle: items.first?.title ?? "练段",
            preview: excerpt(firstText, maxWords: 6),
            allowedParts: map,
            words: words,
            partCount: items.count
        )
    }

    /// 取英文正文前 maxWords 个词，超出以省略号收尾（保留原标点）。
    private static func excerpt(_ text: String, maxWords: Int) -> String {
        let tokens = text.split(whereSeparator: { $0.isWhitespace })
        guard tokens.count > maxWords else { return text }
        return tokens.prefix(maxWords).joined(separator: " ") + "…"
    }

    /// 单段练：3 个不同练段，各 1 段，点「换一换」可重抽。
    static func instant(db: OfflineDB, dayKey: String = LocalDay.key(),
                        manualOffset: Int = 0) -> [ReadingPlan] {
        let shuffled = StableHash.shuffled(pool(db),
                                           seed: "\(db.bundleVersion)|instant|\(dayKey)|\(manualOffset)")
        let picked = Array(shuffled.prefix(itemsPerPlan))
        return picked.enumerated().map { slot, item in
            makePlan(db: db, id: "instant-\(dayKey)-\(manualOffset)", kind: .instant,
                     title: "单段练", items: [item], slot: slot)
        }
    }

    /// 双段练：3 组互不重叠的 2 段组合。
    static func day1(db: OfflineDB, dayKey: String = LocalDay.key()) -> [ReadingPlan] {
        let shuffled = StableHash.shuffled(pool(db), seed: "\(db.bundleVersion)|plan1|\(dayKey)")
        let need = itemsPerPlan * 2
        guard shuffled.count >= need else { return [] }
        let picked = Array(shuffled.prefix(need))
        return (0..<itemsPerPlan).map { slot in
            makePlan(db: db, id: "day1-\(dayKey)", kind: .day1, title: "双段练",
                     items: Array(picked[(slot * 2)..<(slot * 2 + 2)]), slot: slot)
        }
    }

    /// 三段练：3 组互不重叠的 3 段组合，每天重抽。
    static func day3(db: OfflineDB, dayKey: String = LocalDay.key()) -> [ReadingPlan] {
        let shuffled = StableHash.shuffled(pool(db), seed: "\(db.bundleVersion)|plan3|\(dayKey)")
        let need = itemsPerPlan * 3
        guard shuffled.count >= need else { return [] }
        let picked = Array(shuffled.prefix(need))
        return (0..<itemsPerPlan).map { slot in
            makePlan(db: db, id: "day3-\(dayKey)", kind: .day3, title: "三段练",
                     items: Array(picked[(slot * 3)..<(slot * 3 + 3)]), slot: slot)
        }
    }
}
