import Foundation

/// 间隔重复状态机：新词 → 学习中(1/3/7/15/30) → 已掌握。
enum SRSEngine {
    static let intervals = [1, 3, 7, 15, 30]

    static func makeNew(surface: String, lemma: String, translation: String,
                        example: String?, articleID: Int?, now: Date = Date()) -> VocabItem {
        VocabItem(surface: surface.lowercased(), lemma: lemma, translation: translation,
                  example: example, articleId: articleID, status: .new, stage: 0,
                  dueDate: LocalDay.key(now), addedAt: LocalDay.key(now), reviewCount: 0,
                  customDefinition: nil)
    }

    static func apply(_ choice: ReviewChoice, to item: VocabItem, now: Date = Date()) -> VocabItem {
        var out = item
        let calendar = LocalDay.calendar
        switch choice {
        case .remember:
            let nextStage = item.stage + 1
            out.reviewCount = item.reviewCount + 1
            if nextStage >= intervals.count {
                out.stage = intervals.count
                out.status = .mastered
                // 已掌握非终态：30 天后低频抽检一次
                out.dueDate = LocalDay.key(calendar.date(byAdding: .day, value: 30, to: now) ?? now)
            } else {
                out.stage = nextStage
                out.status = .learning
                out.dueDate = LocalDay.key(calendar.date(byAdding: .day, value: intervals[nextStage], to: now) ?? now)
            }
        case .fuzzy:
            let nextStage = max(0, item.stage - 1)
            out.stage = nextStage
            out.status = .learning
            out.reviewCount = item.reviewCount + 1
            out.dueDate = LocalDay.key(calendar.date(byAdding: .day, value: intervals[nextStage], to: now) ?? now)
        case .unknown:
            out.stage = 0
            out.status = .learning
            out.reviewCount = 0
            out.dueDate = LocalDay.key(calendar.date(byAdding: .day, value: 1, to: now) ?? now)
        }
        return out
    }

    static func markMastered(_ item: VocabItem, now: Date = Date()) -> VocabItem {
        var out = item
        out.status = .mastered
        out.stage = intervals.count
        out.dueDate = LocalDay.key(LocalDay.addDays(30, to: now))
        return out
    }

    static func isDue(_ item: VocabItem, on dayKey: String = LocalDay.key()) -> Bool {
        guard let due = item.dueDate else { return false }
        return due <= dayKey
    }

    static func summaryText(_ counts: (remember: Int, fuzzy: Int, unknown: Int), now: Date = Date()) -> String {
        let tomorrow = LocalDay.key(LocalDay.addDays(1, to: now))
        let in3 = LocalDay.key(LocalDay.addDays(3, to: now))
        return "下次复习：明天 \(counts.remember + counts.unknown) 词 · 3 天后 \(counts.fuzzy) 词（\(tomorrow) / \(in3)）"
    }
}
