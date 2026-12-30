import Foundation

/// 每日自译练习计划：本地日历日确定性生成，不联网、不重复、不依赖服务器。
/// 内容全部是 20–120 词的独立练段，无章节顺序、无整章连读。
/// 四种刷新节奏：随机更新 1 段 / 今日更新 2 段 / 3日更新 3 段 / 7日更新 5 段，每组 3 份。
struct ReadingPlan: Identifiable, Hashable {
    enum Kind: String { case instant, today, day3, day7 }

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
    /// 每种节奏的单份段数。
    private static let segments: [ReadingPlan.Kind: Int] = [
        .instant: 1, .today: 2, .day3: 3, .day7: 5
    ]

    private static var cacheKey: String = ""
    private static var cached: [ReadingPlan] = []

    static func plans(db: OfflineDB, dayKey: String = LocalDay.key(),
                      manualOffset: Int = 0) -> [ReadingPlan] {
        let key = "\(db.bundleVersion)|\(dayKey)|\(manualOffset)"
        if cacheKey == key { return cached }
        let base = cycleBase(db: db)
        var result: [ReadingPlan] = []
        // 顺序：随机 → 今日 → 3日 → 7日，由轻到重。
        result.append(contentsOf: makeGroup(db: db, base: base, dayKey: dayKey,
                                            kind: .instant, title: "随机更新",
                                            manualOffset: manualOffset))
        result.append(contentsOf: makeGroup(db: db, base: base, dayKey: dayKey,
                                            kind: .today, title: "今日更新"))
        result.append(contentsOf: makeGroup(db: db, base: base, dayKey: dayKey,
                                            kind: .day3, title: "3日更新"))
        result.append(contentsOf: makeGroup(db: db, base: base, dayKey: dayKey,
                                            kind: .day7, title: "7日更新"))
        cacheKey = key
        cached = result
        return result
    }

    /// 按计划类型分组，保持 随机 / 今日 / 3日 / 7日 顺序，并给出真实的刷新倒计时。
    static func grouped(_ plans: [ReadingPlan], dayKey: String = LocalDay.key()) -> [(kind: ReadingPlan.Kind,
                                                                                     title: String,
                                                                                     subtitle: String,
                                                                                     plans: [ReadingPlan])] {
        let dayNum = dayNumber(dayKey)
        let meta: [(ReadingPlan.Kind, String, Int?, Int)] = [
            (.instant, "随机更新", nil, 1),
            (.today,   "今日更新", 1,   2),
            (.day3,    "3日更新",  3,   3),
            (.day7,    "7日更新",  7,   5)
        ]
        return meta.compactMap { kind, title, period, segments in
            let groupPlans = plans.filter { $0.kind == kind }
            guard !groupPlans.isEmpty else { return nil }
            let countText = "\(segments) 段 / 组 · 今日 \(groupPlans.count) 组"
            let subtitle: String
            if let period {
                let remaining = period - (dayNum % period)
                subtitle = period == 1
                    ? "每天换 · \(countText)"
                    : "每 \(period) 天换 · \(countText) · 距下次更新 \(remaining) 天"
            } else {
                subtitle = "随手换一换 · \(countText)"
            }
            return (kind, title, subtitle, groupPlans)
        }
    }

    // MARK: - 周期与轮转池

    private static func dayNumber(_ dayKey: String) -> Int {
        guard let date = LocalDay.date(fromKey: dayKey) else { return LocalDay.dayNumber() }
        return LocalDay.dayNumber(date)
    }

    /// 固定主顺序：把全部练段洗一次，再为四种节奏各划一段互不重叠的轮转窗口。
    private static func cycleBase(db: OfflineDB) -> [Article] {
        StableHash.shuffled(pool(db), seed: "\(db.bundleVersion)|cycle-base")
    }

    /// 从轮转池中取连续 count 段，超出末尾则绕回开头。
    private static func window(_ items: [Article], start: Int, count: Int) -> [Article] {
        guard !items.isEmpty else { return [] }
        return (0..<count).map { items[(start + $0) % items.count] }
    }

    private static func makeGroup(db: OfflineDB, base: [Article], dayKey: String,
                                  kind: ReadingPlan.Kind, title: String,
                                  manualOffset: Int = 0) -> [ReadingPlan] {
        let perPlan = segments[kind] ?? 1
        let need = itemsPerPlan * perPlan
        let dayNum = dayNumber(dayKey)
        let picked: [Article]

        switch kind {
        case .day7:
            // 7 天一轮，池子 14 轮 × 15 段，共可用 98 天不重复。
            let slot = base.count >= 210 ? Array(base[0..<210]) : base
            let start = (dayNum / 7 % max(1, slot.count / need)) * need
            picked = window(slot, start: start, count: need)
        case .day3:
            // 3 天一轮，独立窗口，不与 7 日组撞段，也不受其边界影响。
            let slot = base.count >= 420 ? Array(base[210..<420]) : base
            let start = (dayNum / 3 % max(1, slot.count / need)) * need
            picked = window(slot, start: start, count: need)
        case .today:
            // 每天一轮，独立窗口，21 天后回到起点。
            let slot = base.count >= 630 ? Array(base[420..<630]) : base
            let start = (dayNum % max(1, slot.count / need)) * need
            picked = window(slot, start: start, count: need)
        case .instant:
            // 随机更新：只从剩余大池里抽，点「换一换」立刻重抽，且与其它三组不撞段。
            let slot = base.count > 630 ? Array(base[630...]) : base
            let shuffled = StableHash.shuffled(slot,
                seed: "\(db.bundleVersion)|instant|\(dayKey)|\(manualOffset)")
            picked = Array(shuffled.prefix(need))
        }

        guard picked.count >= need else { return [] }
        return (0..<itemsPerPlan).map { slotIndex in
            let items = Array(picked[(slotIndex * perPlan)..<(slotIndex * perPlan + perPlan)])
            return makePlan(db: db, id: "\(kind.rawValue)-\(dayKey)-\(manualOffset)",
                            kind: kind, title: title, items: items, slot: slotIndex)
        }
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
}
