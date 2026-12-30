import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath
    @State private var keyword = ""

    private var hits: [SearchHit] { app.offline.search(keyword: keyword, chinese: false) }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.sub)
                    TextField("输入英文关键词", text: $keyword)
                        .font(.body)
                        .keyboardType(.asciiCapable)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.search)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.stroke, lineWidth: 1))

                Text(keyword.isEmpty ? "FTS5 英文全文检索 · 无网络请求" : "找到 \(hits.count) 处命中")
                    .font(.caption)
                    .foregroundStyle(Theme.sub)

                LazyVStack(spacing: 12) {
                    ForEach(hits) { hit in
                        Button {
                            navPath.wrappedValue.append(Route.reader(hit.articleId))
                        } label: {
                            HandDrawnCard(style: .cream, seed: 720 + hit.id) {
                                VStack(alignment: .leading, spacing: 9) {
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(hit.articleTitle)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Theme.ink)
                                            .fixedSize(horizontal: false, vertical: true)
                                        Spacer(minLength: 4)
                                        Text("练段")
                                            .font(.caption)
                                            .foregroundStyle(Theme.sub)
                                    }
                                    Text(highlighted(hit.partEn, keyword: hit.keyword))
                                        .font(.body)
                                        .foregroundStyle(Theme.ink)
                                        .lineLimit(4)
                                    Label("打开练段", systemImage: "arrow.right")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    if !keyword.isEmpty && hits.isEmpty {
                        JournalEmptyState(title: "没有找到匹配段落",
                                          message: "换个英文关键词再试试。",
                                          face: "emojis/face_question")
                    }
                }
            }
        }
        .navigationTitle("搜索")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func highlighted(_ text: String, keyword: String) -> AttributedString {
        var output = AttributedString(text)
        guard let range = text.range(of: keyword, options: .caseInsensitive) else { return output }
        let nsRange = NSRange(range, in: text)
        if let attributedRange = Range(nsRange, in: output) {
            output[attributedRange].foregroundColor = Theme.accent
            output[attributedRange].font = .body.weight(.bold)
        }
        return output
    }
}
