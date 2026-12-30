import SwiftUI

// MARK: - 小手帐数据准备

/// 打开小手帐预览所需的输入：练段 + 日期（手帐集回看旧卡时用记录里的日期）。
struct JournalPreviewInput: Identifiable {
    let id = UUID()
    let articleID: Int
    let dateKey: String
    var fromCollection: Bool = false
    /// 计划摘录当日所选练段；未提供时取该练段前 200 词。
    var allowedParts: [Int: ClosedRange<Int>]? = nil
}

/// 正文摘录：按英文词数截取，词边界截断，超出以「…」收尾。
enum JournalExcerpt {
    static func make(from parts: [ArticlePart], maxWords: Int = 200) -> (text: String, words: Int, truncated: Bool) {
        let full = parts.map(\.en).joined(separator: " ")
        let tokens = full.split(whereSeparator: { $0.isWhitespace })
        let shown = min(maxWords, tokens.count)
        var text = tokens.prefix(shown).joined(separator: " ")
        let truncated = tokens.count > shown
        if truncated { text += "…" }
        return (text, shown, truncated)
    }
}

/// 手帐小卡的日期文案：yyyy-MM-dd → 「M月d日 · 周X」。
enum JournalDateText {
    static func display(for dateKey: String) -> String {
        guard let date = LocalDay.date(fromKey: dateKey) else { return dateKey }
        let comps = LocalDay.calendar.dateComponents([.month, .day, .weekday], from: date)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let weekday = weekdays[max(0, min(6, (comps.weekday ?? 1) - 1))]
        return "\(comps.month ?? 0)月\(comps.day ?? 0)日 · \(weekday)"
    }
}

/// 词卡短释义：取第一个分号/逗号前的词性义项，超长截断。
enum JournalText {
    static func shortMeaning(_ translation: String, limit: Int = 12) -> String {
        let head = translation.split(whereSeparator: { ",，；;。".contains($0) })
            .first.map(String.init) ?? translation
        let trimmed = head.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > limit { return String(trimmed.prefix(limit)) + "…" }
        return trimmed
    }
}

/// 手帐分隔线：虚线，渲染进导出图片。
struct JournalDashedLine: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: size.width, y: 0))
            context.stroke(path, with: .color(Theme.line),
                           style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

// MARK: - 小手帐卡片（预览与导出共用，所见即所得）

struct JournalCardView: View {
    @EnvironmentObject private var app: AppState
    let article: Article
    let excerpt: String
    let excerptWordCount: Int
    let translation: String
    let dateText: String
    let firstLabel: String
    let words: [VocabItem]

    private var flower: String? {
        app.decor.pick(pool: DecorPools.headerFlowers, slot: "flower", pageID: "journal_card")
    }
    private var mascot: String? {
        app.decor.pick(pool: DecorPools.journalMascots, slot: "mascot", pageID: "journal_card")
    }

    var body: some View {
        HandDrawnCard(style: .sticky, seed: 9000 + article.id, fold: true,
                      padding: EdgeInsets(top: 22, leading: 20, bottom: 18, trailing: 20)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Text("\(dateText) · \(firstLabel)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.sub)
                    Spacer(minLength: 6)
                    DecorSticker(name: flower, width: 30)
                }

                HStack(alignment: .center, spacing: 8) {
                    DecorSticker(name: "stickers/book_open_yellow", width: 22)
                    Text(article.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("\(article.tag ?? "阅读") · 本段 \(article.wordCount) 词 · 摘录 \(excerptWordCount) 词")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.sub)

                JournalDashedLine()

                Text(excerpt)
                    .font(.system(size: 12.5, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    JournalDashedLine()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("我的翻译")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                        Text(translation)
                            .font(.system(size: 12.5))
                            .lineSpacing(5)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.mintBg, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(Theme.stroke.opacity(0.7), lineWidth: 1))
                }

                if !words.isEmpty {
                    JournalDashedLine()
                    Text("从这段收的词")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)],
                              alignment: .leading, spacing: 8) {
                        ForEach(words) { word in
                            Text(word.surface)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.85),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .stroke(Theme.stroke.opacity(0.8), lineWidth: 1))
                        }
                    }
                }

                JournalDashedLine()

                HStack(alignment: .bottom, spacing: 10) {
                    Text("恋恋不忘，\n必有回响。")
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .lineSpacing(3)
                        .foregroundStyle(Theme.accent)
                    Spacer(minLength: 8)
                    DecorSticker(name: mascot, width: 62)
                }
            }
        }
    }
}

// MARK: - 小手帐预览弹层

struct JournalPreviewSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let input: JournalPreviewInput

    @State private var shareImage: UIImage?
    @State private var isSharing = false

    private var article: Article? { app.offline.article(id: input.articleID) }
    private var selectedParts: [ArticlePart] {
        let all = app.offline.parts(articleID: input.articleID)
        if let allowed = input.allowedParts?[input.articleID] {
            let filtered = all.filter { allowed.contains($0.order) }
            return filtered.isEmpty ? all : filtered
        }
        return all
    }
    private var excerptInfo: (text: String, words: Int, truncated: Bool) {
        JournalExcerpt.make(from: selectedParts, maxWords: 200)
    }
    /// 手帐中展示读者自己保存的中文译文；手帐集回看时优先用生成当时的快照。
    private var translationText: String {
        if input.fromCollection, let record = matchingRecord,
           let snapshot = record.translation, !snapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return snapshot
        }
        return selectedParts.compactMap { part in
            let text = app.store.userTranslation(articleID: part.articleId, partOrder: part.order)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }.joined(separator: "\n")
    }
    private var collectedWords: [VocabItem] {
        app.store.vocab(fromArticleID: input.articleID, on: input.dateKey, limit: 3)
    }
    private var firstLabel: String {
        input.dateKey == LocalDay.key() ? "今日第一段" : "当天第一段"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let article {
                        JournalCardView(article: article,
                                        excerpt: excerptInfo.text,
                                        excerptWordCount: excerptInfo.words,
                                        translation: translationText,
                                        dateText: JournalDateText.display(for: input.dateKey),
                                        firstLabel: firstLabel,
                                        words: collectedWords)
                            .frame(maxWidth: 340)
                        actions(article: article)
                    } else {
                        JournalEmptyState(title: "找不到这段练习",
                                          message: "它可能不在当前离线包里，请回到手帐集换一张。")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(JournalBackground())
            .navigationTitle("小手帐预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .sheet(isPresented: $isSharing) {
                if let shareImage {
                    ShareSheet(items: [shareImage])
                }
            }
        }
        .onAppear {
            // 从手帐集回看时还原当时的贴纸组合。
            if input.fromCollection, let record = matchingRecord {
                app.store.setDecorOffset(record.decorIndex, for: "journal_card")
            }
        }
    }

    private var matchingRecord: JournalRecord? {
        app.store.journalRecords().first {
            $0.articleId == input.articleID && $0.dateKey == input.dateKey
        }
    }

    private func actions(article: Article) -> some View {
        VStack(spacing: 10) {
            PrimaryButton("存到相册", sticker: "stickers/sparkle_card") {
                save(article: article)
            }
            .frame(maxWidth: 340)
            PrimaryButton("换一张贴纸", style: .soft) {
                app.bumpDecor(for: "journal_card")
            }
            .frame(maxWidth: 340)
            Text("点「存到相册」后在系统面板里选择「存储图像」")
                .font(.caption)
                .foregroundStyle(Theme.sub)
        }
    }

    /// 渲染卡片为 3 倍图并写入手帐集记录，然后调起系统分享面板。
    @MainActor
    private func save(article: Article) {
        let rendered = renderImage(article: article)
        guard let image = rendered else {
            app.showToast("生成失败，请重试")
            return
        }
        app.store.addJournalRecord(articleID: article.id,
                                   dateKey: input.dateKey,
                                   decorIndex: app.store.decorOffset(for: "journal_card"),
                                   excerptWords: excerptInfo.words,
                                   translation: translationText)
        app.refresh()
        shareImage = image
        isSharing = true
    }

    /// 导出用卡片：固定 360pt 宽、3 倍分辨率（1080 宽），带一圈奶油纸边。
    @MainActor
    private func renderImage(article: Article) -> UIImage? {
        let card = JournalCardView(article: article,
                                   excerpt: excerptInfo.text,
                                   excerptWordCount: excerptInfo.words,
                                   translation: translationText,
                                   dateText: JournalDateText.display(for: input.dateKey),
                                   firstLabel: firstLabel,
                                   words: collectedWords)
            .environmentObject(app)
            .padding(14)
            .background(Theme.paper)
            .frame(width: 360)
            .fixedSize(horizontal: false, vertical: true)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

// MARK: - 手帐集

struct JournalCollectionView: View {
    @EnvironmentObject private var app: AppState
    @State private var previewInput: JournalPreviewInput?
    @State private var refreshID = UUID()

    private var records: [JournalRecord] {
        _ = refreshID
        return app.store.journalRecords()
    }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    JournalSectionTitle("我的手帐", detail: "\(records.count) 张",
                                        sectionID: "journal_collection")
                    Spacer()
                }

                if records.isEmpty {
                    JournalEmptyState(
                        title: "还没有小手帐",
                        message: "在今日页点「今日手帐」，把今天完成的第一段练习做成小卡存起来。")
                } else {
                    ForEach(records) { record in
                        Button {
                            previewInput = JournalPreviewInput(articleID: record.articleId,
                                                               dateKey: record.dateKey,
                                                               fromCollection: true)
                        } label: {
                            row(record)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                app.store.deleteJournalRecord(record.id)
                                refreshID = UUID()
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("手帐集")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewInput) { input in
            JournalPreviewSheet(input: input)
                .environmentObject(app)
        }
    }

    private func row(_ record: JournalRecord) -> some View {
        HandDrawnCard(style: record.id % 2 == 0 ? .sticky : .stickyMint,
                      seed: 9500 + record.id, fold: true) {
            HStack(alignment: .center, spacing: 12) {
                DecorSticker(name: "stickers/book_pencil", width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    Text(app.offline.article(id: record.articleId)?.title ?? "这段练习已不在离线包")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Text("\(JournalDateText.display(for: record.dateKey)) · 摘录 \(record.excerptWords) 词")
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                }
                .layoutPriority(1)
                DecorSticker(
                    name: app.decor.pick(pool: DecorPools.headerFlowers,
                                         slot: "journal_row_\(record.id)",
                                         pageID: "journal_collection"),
                    width: 26
                )
            }
        }
    }
}
