import SwiftUI

/// 语境复习：先「英文词 + 原句挖空」自己想，再翻面核对 ECDICT 词义与自己当时的译文，最后自评。
/// 复习节奏仍沿用 1 / 3 / 7 / 15 / 30 天间隔重复，不丢已有进度。
struct ReviewView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigationPath) private var navPath

    @State private var queue: [VocabItem] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var showMyTranslation = false
    @State private var finished = false
    @State private var counts = (remember: 0, fuzzy: 0, unknown: 0)
    @State private var dueSchedule: [String: Int] = [:]
    @State private var confirmRemove = false

    private var current: VocabItem? { queue.indices.contains(index) ? queue[index] : nil }
    private var lookup: LookupResult? { current.flatMap { app.offline.lookup($0.surface) } }
    private var sourceArticleTitle: String? {
        guard let id = current?.articleId else { return nil }
        return app.offline.article(id: id)?.title
    }
    private var savedTranslation: String? {
        guard let id = current?.articleId else { return nil }
        guard let raw = app.store.userTranslation(articleID: id, partOrder: 0) else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }
    private var definitionText: String {
        guard let item = current else { return "" }
        let zh = DictionaryText.clean(item.displayTranslation)
        return zh.isEmpty ? (lookup?.definition ?? "") : zh
    }

    var body: some View {
        Group {
            if finished {
                ReviewSummaryView(counts: counts, dueSchedule: dueSchedule)
            } else if let item = current {
                JournalScroll {
                    VStack(spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("第 \(index + 1) 个，共 \(queue.count) 个")
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.sub)
                                Spacer()
                                DecorSticker(name: "objects/obj_alarm", width: 32)
                            }
                            ProgressView(value: Double(index + 1), total: Double(queue.count))
                                .tint(Theme.accent)
                        }

                        reviewCard(item)

                        if revealed {
                            answerCard(item)
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 10) { reviewButtons }
                                VStack(spacing: 10) { reviewButtons }
                            }
                        } else {
                            PrimaryButton("翻看释义", sticker: "stickers/book_open_yellow", style: .soft) {
                                withAnimation(.easeOut(duration: 0.18)) { revealed = true }
                            }
                            Text("先想想：这句怎么翻？这个词在句里是什么意思？")
                                .font(.caption)
                                .foregroundStyle(Theme.sub)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Button { confirmRemove = true } label: {
                            Label("彻底移除（可撤销）", systemImage: "trash")
                                .font(.subheadline)
                                .foregroundStyle(Theme.sub)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .confirmationDialog("彻底移除这个词？", isPresented: $confirmRemove,
                                    titleVisibility: .visible) {
                    Button("标记已掌握") { markMastered(item) }
                    Button("彻底移除", role: .destructive) { remove(item) }
                    Button("取消", role: .cancel) {}
                } message: {
                    Text("彻底移除会清除复习进度，可在提示条中撤销。")
                }
            } else {
                JournalScroll {
                    VStack(spacing: 18) {
                        JournalEmptyState(title: "今日复习已完成",
                                          message: "明天再来，或先练一段新段落。")
                        PrimaryButton("回到今日练段", sticker: "stickers/book_open_yellow") {
                            openTodayPlan()
                        }
                    }
                    .padding(.top, 40)
                }
            }
        }
        .background(JournalBackground())
        .navigationTitle(finished ? "复习完成" : "语境复习")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { queue = app.store.dueWords() }
    }

    // MARK: - 正面：英文词 + 原句挖空

    private func reviewCard(_ item: VocabItem) -> some View {
        HandDrawnCard(style: .peach, seed: 1300 + index,
                      padding: EdgeInsets(top: 24, leading: 18, bottom: 20, trailing: 18)) {
            VStack(alignment: .leading, spacing: 14) {
                Text(item.surface)
                    .font(.largeTitle.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)

                if item.lemma.lowercased() != item.surface.lowercased() {
                    TagChip("原型：\(item.lemma)", tone: .peach)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                WobblyDivider()

                Text("回到原句")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.sub)
                if let example = item.example, !example.isEmpty {
                    sentenceView(example, target: item.surface, fallback: item.lemma)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("先回想这个词的意思，再翻看释义。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                }
            }
        }
    }

    /// 翻面前把目标词挖空；翻面后以主题色高亮，让词义回到原句里核对。
    @ViewBuilder
    private func sentenceView(_ sentence: String, target: String, fallback: String) -> some View {
        let range = matchRange(of: target, in: sentence) ?? matchRange(of: fallback, in: sentence)
        if let r = range {
            let prefix = String(sentence[..<r.lowerBound])
            let matched = String(sentence[r])
            let suffix = String(sentence[r.upperBound...])
            Text(prefix)
            + (revealed
               ? Text(matched).fontWeight(.bold).foregroundColor(Theme.accent)
               : Text("＿＿＿").fontWeight(.bold).foregroundColor(Theme.accent))
            + Text(suffix)
        } else {
            Text(sentence)
        }
    }

    private func matchRange(of word: String, in sentence: String) -> Range<String.Index>? {
        guard !word.isEmpty else { return nil }
        let pattern = "(?i)\\b" + NSRegularExpression.escapedPattern(for: word) + "\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = sentence as NSString
        guard let m = regex.firstMatch(in: sentence, range: NSRange(location: 0, length: ns.length)),
              let r = Range(m.range, in: sentence) else { return nil }
        return r
    }

    // MARK: - 翻面：词义 / 音标 / 可选自译对照

    private func answerCard(_ item: VocabItem) -> some View {
        HandDrawnCard(style: .cream, seed: 1400 + index,
                      padding: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18)) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    if let phonetic = lookup?.phonetic, !phonetic.isEmpty {
                        Text(phonetic).font(.subheadline).foregroundStyle(Theme.sub)
                    }
                    if let bnc = lookup?.bnc, bnc > 0 {
                        TagChip("BNC \(bnc)", tone: .mint)
                    }
                    Spacer(minLength: 0)
                }

                if !definitionText.isEmpty {
                    Text(definitionText)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("离线词典暂未收录该词，可结合原句判断或在生词本补写释义。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                }

                if let title = sourceArticleTitle {
                    Text("来自《\(title)》")
                        .font(.caption2)
                        .foregroundStyle(Theme.sub)
                }
                Text("单词释义来自 ECDICT · 仅供参考，不提供整段参考译文")
                    .font(.caption2)
                    .foregroundStyle(Theme.sub)

                if let saved = savedTranslation {
                    WobblyDivider()
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { showMyTranslation.toggle() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: showMyTranslation ? "chevron.up" : "chevron.down")
                            Text(showMyTranslation ? "收起我当时写的译文" : "看我当时写的译文")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    if showMyTranslation {
                        Text(saved)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(10)
                            .background(Theme.soft.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    // MARK: - 三档自评（沿用 SRS 阶段）

    @ViewBuilder
    private var reviewButtons: some View {
        reviewButton("没思路", "重置为 1 天", state: "不认识", fallback: "emojis/face_worried", style: .ghost) {
            apply(.unknown)
        }
        reviewButton("有点卡", "回退一级", state: "模糊", fallback: "emojis/face_shy_nibble", style: .soft) {
            apply(.fuzzy)
        }
        reviewButton("这句会翻", "推进下一阶段", state: "记住了", fallback: "emojis/face_happy_open", style: .solid) {
            apply(.remember)
        }
    }

    private func reviewButton(_ title: String, _ subtitle: String, state: String, fallback: String,
                              style: PrimaryButton.Style,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                DecorSticker(name: app.decor.face(for: state, pageID: "review") ?? fallback, width: 24)
                Text(title).font(.subheadline.weight(.semibold))
                Text(subtitle).font(.caption2)
            }
            .foregroundStyle(style == .solid ? Color.white : (style == .soft ? Theme.accent : Theme.sub))
            .frame(maxWidth: .infinity, minHeight: 72)
            .padding(.horizontal, 8)
            .background(style == .solid ? Theme.accent : (style == .soft ? Theme.soft : Color.white.opacity(0.75)),
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke.opacity(0.8), lineWidth: 1))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func apply(_ choice: ReviewChoice) {
        guard let item = current else { return }
        let updated = SRSEngine.apply(choice, to: item)
        app.store.updateWord(updated)
        switch choice {
        case .remember: counts.remember += 1
        case .fuzzy: counts.fuzzy += 1
        case .unknown: counts.unknown += 1
        }
        if let due = updated.dueDate { dueSchedule[due, default: 0] += 1 }
        advance()
    }

    private func markMastered(_ item: VocabItem) {
        let updated = SRSEngine.markMastered(item)
        app.store.updateWord(updated)
        if let due = updated.dueDate { dueSchedule[due, default: 0] += 1 }
        app.showToast("已标记掌握 · \(item.surface)")
        confirmRemove = false
        advance()
    }

    private func remove(_ item: VocabItem) {
        app.store.removeWord(item.surface)
        confirmRemove = false
        app.offerUndoRemove(item)
        advance()
    }

    private func advance() {
        index += 1
        revealed = false
        showMyTranslation = false
        app.refresh()
        if index >= queue.count { finished = true }
    }

    /// 复习结束后直接进入今日第一组自译练习，形成「攒词汇 → 翻得更顺」的闭环。
    private func openTodayPlan() {
        let plans = ReadingPlanEngine.plans(db: app.offline, dayKey: app.dayKey,
                                            manualOffset: app.store.intSetting("manual_offset"))
        app.selectedTab = 0
        if let first = plans.first {
            navPath.wrappedValue.append(Route.planReader(first))
        }
        dismiss()
    }
}

struct ReviewSummaryView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.navigationPath) private var navPath
    let counts: (remember: Int, fuzzy: Int, unknown: Int)
    let dueSchedule: [String: Int]

    private var scheduleText: String {
        let entries = dueSchedule.sorted { $0.key < $1.key }
        guard !entries.isEmpty else { return "这次复习已全部安排好" }
        return entries.prefix(3).map { day, n in
            "\(relativeDay(day)) \(n) 词"
        }.joined(separator: " · ")
    }

    private func relativeDay(_ day: String) -> String {
        guard let target = LocalDay.date(fromKey: day) else { return day }
        let today = LocalDay.calendar.startOfDay(for: Date())
        let diff = LocalDay.calendar.dateComponents([.day], from: today,
                                                    to: LocalDay.calendar.startOfDay(for: target)).day ?? 0
        switch diff {
        case 0: return "今天"
        case 1: return "明天"
        case 2: return "后天"
        default: return diff > 0 ? "\(diff) 天后" : day
        }
    }

    private func openTodayPlan() {
        let plans = ReadingPlanEngine.plans(db: app.offline, dayKey: app.dayKey,
                                            manualOffset: app.store.intSetting("manual_offset"))
        app.selectedTab = 0
        if let first = plans.first {
            navPath.wrappedValue.append(Route.planReader(first))
        }
        dismiss()
    }

    var body: some View {
        JournalScroll {
            VStack(spacing: 18) {
                HandDrawnCard(style: .peach, seed: 1400,
                              padding: EdgeInsets(top: 24, leading: 18, bottom: 22, trailing: 18)) {
                    VStack(spacing: 14) {
                        Button { app.bumpDecor(for: "review_summary") } label: {
                            DecorSticker(
                                name: app.decor.pick(pool: DecorPools.reviewMascots,
                                                     slot: "summary_mascot", pageID: "review_summary"),
                                width: 104
                            )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("换一张结算贴纸")
                        Text("今天复习完啦！")
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Theme.ink)
                        Text("\(counts.remember + counts.fuzzy + counts.unknown) 个词已按原句核对并推进")
                            .font(.subheadline)
                            .foregroundStyle(Theme.sub)
                            .multilineTextAlignment(.center)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 12)], spacing: 12) {
                            JournalStat(value: "\(counts.remember)", label: "这句会翻", color: Theme.accent)
                            JournalStat(value: "\(counts.fuzzy)", label: "有点卡")
                            JournalStat(value: "\(counts.unknown)", label: "没思路")
                        }
                        Text("下次复习：\(scheduleText)")
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(spacing: 5) {
                            Text(JournalIdea.motto)
                                .font(.system(.headline, design: .serif).weight(.semibold))
                                .foregroundStyle(Theme.accent)
                            Text(JournalIdea.reviewNote)
                                .font(.subheadline)
                                .foregroundStyle(Theme.sub)
                        }
                        .padding(.top, 4)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.top, 30)

                PrimaryButton("回到今日练段", sticker: "stickers/book_open_yellow") {
                    openTodayPlan()
                }
                PrimaryButton("返回今日", style: .ghost) { dismiss() }
            }
        }
    }
}
