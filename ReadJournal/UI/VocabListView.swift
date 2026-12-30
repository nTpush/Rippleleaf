import SwiftUI

struct VocabListView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath
    @State private var keyword = ""
    @State private var sortMode: SortMode = .recent

    private enum SortMode: String, CaseIterable {
        case recent = "最近加入"
        case bnc = "高频优先"
        case reviews = "复习次数"
    }

    private var stats: (new: Int, learning: Int, mastered: Int) { app.store.stats }
    private var items: [VocabItem] {
        let sqlSort = sortMode == .reviews ? "freq" : "added"
        let base = app.store.filterWords(status: nil, keyword: keyword.isEmpty ? nil : keyword,
                                         minReviews: nil, maxReviews: nil, addedWithinDays: nil,
                                         sort: sqlSort, limit: 5000)
        if sortMode == .bnc {
            // BNC 词频排名数字越小越常用，按高频优先排列，便于看出词汇量积累。
            return Array(base.sorted { lhs, rhs in
                let a = app.offline.lookup(lhs.surface)?.bnc ?? Int.max
                let b = app.offline.lookup(rhs.surface)?.bnc ?? Int.max
                return a == b ? lhs.surface < rhs.surface : a < b
            }.prefix(60))
        }
        return Array(base.prefix(60))
    }
    private var dueCount: Int { app.store.dueWords().count }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 16) {
                statsCard

                Picker("生词排序", selection: $sortMode) {
                    ForEach(SortMode.allCases, id: \.self) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                HStack {
                    JournalSectionTitle(sortMode.rawValue, detail: "\(items.count) 个", sectionID: "vocab_recent")
                    Spacer()
                    Button { navPath.wrappedValue.append(Route.vocabFilter) } label: {
                        Label("筛选", systemImage: "slider.horizontal.3")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.accent)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                }

                if items.isEmpty {
                    VStack(spacing: 14) {
                        JournalEmptyState(title: keyword.isEmpty ? "还没有生词" : "没有匹配的生词",
                                          message: keyword.isEmpty ? "做练习时双击单词，就能收进生词本。" : "试试其他关键词。")
                        if items.isEmpty, keyword.isEmpty {
                            PrimaryButton("去练一段", systemImage: "book", style: .soft) {
                                app.selectedTab = 1
                            }
                        }
                    }
                } else {
                    LazyVStack(spacing: 12) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            vocabCard(item, index: index)
                        }
                    }
                }

                PrimaryButton(dueCount > 0 ? "开始今日复习 · \(dueCount) 词" : "查看复习页",
                              sticker: "stickers/check_circle") {
                    navPath.wrappedValue.append(Route.review)
                }
            }
        }
        .navigationTitle("生词")
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $keyword, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "搜索生词")
        .keyboardType(.asciiCapable)
    }

    private var statsCard: some View {
        HandDrawnCard(style: .cream, seed: 1001) {
            VStack(spacing: 12) {
                HStack {
                    Text("学习进度")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Spacer()
                    Button { app.bumpDecor(for: "vocab_stat") } label: {
                        DecorSticker(name: app.decor.pick(pool: DecorPools.statObjects,
                                                          slot: "vocab_stat", pageID: "vocab"), width: 32)
                    }
                    .buttonStyle(.plain)
                    .frame(width: 40, height: 40)
                    .accessibilityLabel("换一张生词本贴纸")
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 12)], spacing: 12) {
                    JournalStat(value: "\(stats.new)", label: "新词")
                    JournalStat(value: "\(stats.learning)", label: "学习中", color: Theme.accent)
                    JournalStat(value: "\(stats.mastered)", label: "已掌握", color: Theme.mint)
                }
            }
        }
    }

    private func vocabCard(_ item: VocabItem, index: Int) -> some View {
        HandDrawnCard(style: index % 2 == 0 ? .white : .cream, seed: 1100 + index) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top, spacing: 8) {
                    Text(item.surface)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: 4)
                    TagChip(item.status.rawValue, tone: item.status == .mastered ? .mint : .peach)
                }
                if sortMode == .bnc, let bnc = app.offline.lookup(item.surface)?.bnc, bnc > 0 {
                    TagChip("BNC \(bnc)", tone: .mint)
                }
                if item.lemma.lowercased() != item.surface.lowercased() {
                    Text("原型：\(item.lemma)")
                        .font(.caption)
                        .foregroundStyle(Theme.accent)
                }
                if !item.displayTranslation.isEmpty {
                    Text(item.displayTranslation)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let example = item.example, !example.isEmpty {
                    Text(example)
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 8) {
                    Text(item.progressText)
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                    Spacer()
                }
            }
        }
    }
}
