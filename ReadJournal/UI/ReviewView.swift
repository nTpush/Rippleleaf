import SwiftUI

struct ReviewView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var queue: [VocabItem] = []
    @State private var index = 0
    @State private var finished = false
    @State private var counts = (remember: 0, fuzzy: 0, unknown: 0)
    @State private var confirmRemove = false

    private var current: VocabItem? { queue.indices.contains(index) ? queue[index] : nil }
    private var sourceArticleTitle: String? {
        guard let id = current?.articleId else { return nil }
        return app.offline.article(id: id)?.title
    }

    var body: some View {
        Group {
            if finished {
                ReviewSummaryView(counts: counts)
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

                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) { reviewButtons }
                            VStack(spacing: 10) { reviewButtons }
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
                        PrimaryButton("去练一段新段落", sticker: "stickers/book_open_yellow") {
                            app.selectedTab = 1
                            dismiss()
                        }
                    }
                    .padding(.top, 40)
                }
            }
        }
        .background(JournalBackground())
        .navigationTitle(finished ? "复习完成" : "今日复习")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear { queue = app.store.dueWords() }
    }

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

                if let title = sourceArticleTitle {
                    Text("来自《\(title)》")
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let example = item.example {
                    Text(example)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(4)
                        .fixedSize(horizontal: false, vertical: true)
                }

            }
        }
    }

    @ViewBuilder
    private var reviewButtons: some View {
        reviewButton("不认识", "重置为 1 天", state: "不认识", fallback: "emojis/face_worried", style: .ghost) {
            apply(.unknown)
        }
        reviewButton("模糊", "回退一级", state: "模糊", fallback: "emojis/face_shy_nibble", style: .soft) {
            apply(.fuzzy)
        }
        reviewButton("记住了", "推进下一阶段", state: "记住了", fallback: "emojis/face_happy_open", style: .solid) {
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
        var updated = SRSEngine.apply(choice, to: item)
        updated.customDefinition = item.customDefinition
        app.store.updateWord(updated)
        switch choice {
        case .remember: counts.remember += 1
        case .fuzzy: counts.fuzzy += 1
        case .unknown: counts.unknown += 1
        }
        advance()
    }

    private func markMastered(_ item: VocabItem) {
        app.store.updateWord(SRSEngine.markMastered(item))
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
        app.refresh()
        if index >= queue.count { finished = true }
    }
}

struct ReviewSummaryView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let counts: (remember: Int, fuzzy: Int, unknown: Int)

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
                        Text("\(counts.remember + counts.fuzzy + counts.unknown) 个词已推进到下一次复习")
                            .font(.subheadline)
                            .foregroundStyle(Theme.sub)
                            .multilineTextAlignment(.center)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 12)], spacing: 12) {
                            JournalStat(value: "\(counts.remember)", label: "记住了", color: Theme.accent)
                            JournalStat(value: "\(counts.fuzzy)", label: "模糊")
                            JournalStat(value: "\(counts.unknown)", label: "不认识")
                        }
                        Text(SRSEngine.summaryText(counts))
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                            .multilineTextAlignment(.center)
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

                PrimaryButton("去练一段新段落", sticker: "stickers/book_open_yellow") {
                    app.selectedTab = 1
                    dismiss()
                }
                PrimaryButton("返回今日", style: .ghost) { dismiss() }
            }
        }
    }
}
