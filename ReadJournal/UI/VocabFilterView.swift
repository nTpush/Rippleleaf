import SwiftUI

struct VocabFilterView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var addedWithinDays = 0
    @State private var status: VocabStatus?
    @State private var reviewBucket = 0
    @State private var sort = "added"
    @State private var limit = 20

    private var resultCount: Int {
        app.store.filterWords(status: status, keyword: nil,
                              minReviews: reviewBucket == 2 ? 1 : nil,
                              maxReviews: reviewBucket == 1 ? 0 : (reviewBucket == 2 ? 3 : nil),
                              addedWithinDays: addedWithinDays > 0 ? addedWithinDays : nil,
                              sort: sort, limit: limit).count
    }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 16) {
                HandDrawnCard(style: .sticky, seed: 1200, fold: true) {
                    VStack(alignment: .leading, spacing: 18) {
                        filterGroup("加入时间") {
                            ForEach([(0, "全部"), (1, "今天"), (7, "近 7 天"), (30, "近 30 天")], id: \.0) { value, title in
                                FilterChip(text: title, on: addedWithinDays == value) { addedWithinDays = value }
                            }
                        }
                        filterGroup("掌握状态") {
                            FilterChip(text: "全部", on: status == nil) { status = nil }
                            ForEach(VocabStatus.allCases, id: \.self) { value in
                                FilterChip(text: value.rawValue, on: status == value) { status = value }
                            }
                        }
                        filterGroup("复习次数") {
                            ForEach([(0, "不限"), (1, "0 次"), (2, "1–3 次"), (3, "≥ 4 次")], id: \.0) { value, title in
                                FilterChip(text: title, on: reviewBucket == value) { reviewBucket = value }
                            }
                        }
                        filterGroup("排序方式") {
                            ForEach([("added", "加入时间"), ("freq", "复习次数"), ("alpha", "字母")], id: \.0) { value, title in
                                FilterChip(text: title, on: sort == value) { sort = value }
                            }
                        }
                        filterGroup("本次数量") {
                            ForEach([10, 20, 50, 100], id: \.self) { value in
                                FilterChip(text: "\(value)", on: limit == value) { limit = value }
                            }
                        }
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) { footerButtons }
                    VStack(spacing: 12) { footerButtons }
                }
            }
        }
        .navigationTitle("筛选生词")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private var footerButtons: some View {
        PrimaryButton("重置", style: .ghost) {
            addedWithinDays = 0
            status = nil
            reviewBucket = 0
            sort = "added"
            limit = 20
        }
        PrimaryButton("查看 \(resultCount) 个词") {
            app.store.setStringSetting("filter_limit", "\(limit)")
            dismiss()
        }
    }

    private func filterGroup<Content: View>(_ title: String,
                                            @ViewBuilder chips: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 6)],
                      alignment: .leading, spacing: 4) {
                chips()
            }
        }
    }
}
