import SwiftUI

struct ArticleListView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath
    @State private var selectedTag = "全部"
    @State private var sort = "id"
    @State private var wordBucket = 0
    @State private var statIndex = 0
    @State private var page = 1

    private let pageSize = 60
    private var tags: [String] { ["全部"] + Array(app.offline.allTags().prefix(10)) }

    /// 右上角的统计口径每次进入换一种，且不与上一次重复。
    private enum ListStatPicker {
        static let count = 6
        static var last = -1
        static func next() -> Int {
            var n = Int.random(in: 0..<count)
            if n == last { n = (n + 1) % count }
            last = n
            return n
        }
    }

    private var statText: String {
        let store = app.store
        let read = store.readRecords().count
        let today = store.todayReadCount()
        let vocab = store.allVocab().count
        let due = store.dueWords().count
        let translations = store.userTranslationCount()
        let journals = store.journalRecords().count
        let favorites = store.favoriteIDs().count
        let list = filteredItems
        let pageItems = items
        let totalWords = list.reduce(0) { $0 + $1.wordCount }
        let pageWords = pageItems.reduce(0) { $0 + $1.wordCount }
        let avgWords = pageItems.isEmpty ? 0 : pageWords / pageItems.count

        switch statIndex % ListStatPicker.count {
        case 0: return "今日 \(today) 段 · 累计 \(read) 段"
        case 1: return "生词 \(vocab) 词 · 待复习 \(due) 词"
        case 2: return "自译 \(translations) 段 · 手帐 \(journals) 张"
        case 3: return "当前 \(list.count) 段 · \(totalWords) 词"
        case 4: return "已读 \(read) 段 · 收藏 \(favorites) 段"
        default: return "本页 \(pageItems.count) 段 · 均 \(avgWords) 词"
        }
    }

    private var filteredItems: [Article] {
        let minWords = wordBucket == 1 ? 20 : (wordBucket == 2 ? 51 : (wordBucket == 3 ? 81 : 0))
        let maxWords: Int? = wordBucket == 1 ? 50 : (wordBucket == 2 ? 80 : (wordBucket == 3 ? 120 : nil))
        return app.offline.articles(minWords: minWords, maxWords: maxWords,
                                    tag: selectedTag == "全部" ? nil : selectedTag, sort: sort)
    }

    private var totalPages: Int {
        max(1, (filteredItems.count + pageSize - 1) / pageSize)
    }

    private var items: [Article] {
        let start = (page - 1) * pageSize
        guard start < filteredItems.count else { return [] }
        return Array(filteredItems.dropFirst(start).prefix(pageSize))
    }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("共 \(app.offline.totalArticleCount()) 段独立英文练习 · 自译存本机 · 全部离线可读")
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                    Spacer(minLength: 4)
                    Button { app.bumpDecor(for: "article_header") } label: {
                        DecorSticker(
                            name: app.decor.pick(pool: ["stickers/magnifier", "mascots/mascot_corgi_search",
                                                        "stickers/book_open_cream"],
                                                 slot: "header", pageID: "article_header"),
                            width: 34
                        )
                    }
                    .buttonStyle(.plain)
                    .frame(width: 40, height: 40)
                    .accessibilityLabel("换一张练习贴纸")
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(tags, id: \.self) { tag in
                            FilterChip(text: tag, on: selectedTag == tag) { selectedTag = tag }
                        }
                    }
                    .padding(.vertical, 1)
                }

                HStack(spacing: 14) {
                    Menu {
                        Button("默认顺序") { sort = "id" }
                        Button("篇幅从短到长") { sort = "word_count_asc" }
                        Button("篇幅从长到短") { sort = "word_count_desc" }
                    } label: {
                        Label("排序", systemImage: "arrow.up.arrow.down")
                            .font(.subheadline)
                            .frame(minHeight: 44)
                    }
                    Menu {
                        Button("全部篇幅") { wordBucket = 0 }
                        Button("20–50 词") { wordBucket = 1 }
                        Button("50–80 词") { wordBucket = 2 }
                        Button("80–120 词") { wordBucket = 3 }
                    } label: {
                        Label("篇幅", systemImage: "line.3.horizontal.decrease")
                            .font(.subheadline)
                            .frame(minHeight: 44)
                    }
                    Spacer()
                    Button {
                        statIndex = (statIndex + 1) % ListStatPicker.count
                        ListStatPicker.last = statIndex
                    } label: {
                        Text(statText)
                            .font(.caption2)
                            .foregroundStyle(Theme.sub)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .buttonStyle(.plain)
                    .frame(minHeight: 44)
                    .accessibilityLabel("点击切换统计口径")
                }
                .foregroundStyle(Theme.accent)

                if filteredItems.count > pageSize {
                    HStack(spacing: 12) {
                        Button {
                            page = max(1, page - 1)
                        } label: {
                            Label("上一页", systemImage: "chevron.left")
                                .font(.subheadline.weight(.medium))
                                .frame(minHeight: 44)
                        }
                        .disabled(page <= 1)
                        Spacer(minLength: 0)
                        Text("第 \(page) / \(totalPages) 页 · 本页 \(items.count) 段")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.sub)
                        Spacer(minLength: 0)
                        Button {
                            page = min(totalPages, page + 1)
                        } label: {
                            Label("下一页", systemImage: "chevron.right")
                                .font(.subheadline.weight(.medium))
                                .frame(minHeight: 44)
                        }
                        .disabled(page >= totalPages)
                    }
                    .foregroundStyle(Theme.accent)
                }

                LazyVStack(spacing: 12) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, article in
                        Button { navPath.wrappedValue.append(Route.reader(article.id)) } label: {
                            let style: Theme.CardStyle = index % 3 == 0 ? .sticky : (index % 3 == 1 ? .cream : .mint)
                            ArticleRowCard(article: article, style: style, fold: index % 3 == 0)
                        }
                        .buttonStyle(.plain)
                    }
                }

            }
        }
        .onAppear { statIndex = ListStatPicker.next() }
        .onChange(of: selectedTag) { _ in page = 1 }
        .onChange(of: sort) { _ in page = 1 }
        .onChange(of: wordBucket) { _ in page = 1 }
        .navigationTitle("练习")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                JournalIconButton(systemName: "magnifyingglass", label: "搜索练段") {
                    navPath.wrappedValue.append(Route.search)
                }
            }
        }
    }
}

struct ArticleRowCard: View {
    @EnvironmentObject private var app: AppState
    let article: Article
    var style: Theme.CardStyle = .white
    var fold: Bool = false

    var body: some View {
        HandDrawnCard(style: style, seed: 600 + article.id, fold: fold) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 8) {
                    TagChip(article.tag ?? "阅读", tone: style == .sticky ? .peach : .mint)
                    Text("\(article.wordCount) 词 · 约 \(max(1, article.wordCount / 85)) 分钟")
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 4)
                    if app.store.isFavorite(article.id) {
                        DecorSticker(name: "stickers/heart_card", width: 22)
                    }
                    if app.store.isRead(article.id) {
                        Label("已读", systemImage: "checkmark")
                            .font(.caption)
                            .foregroundStyle(Theme.mint)
                            .labelStyle(.titleAndIcon)
                    }
                }
                Text(article.title)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .contentShape(Rectangle())
    }
}
