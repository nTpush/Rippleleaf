import SwiftUI
import AVFoundation

/// 纯英文词汇速览：不显示任何中文释义，仅支持朗读与加入生词本。
struct LookupSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let surface: String
    let articleID: Int
    let example: String?

    @State private var added = false
    private let speech = AVSpeechSynthesizer()

    private var existing: VocabItem? { app.store.vocabItem(surface.lowercased()) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .center, spacing: 12) {
                    DecorSticker(name: app.decor.face(for: "已掌握", pageID: "lookup") ?? "emojis/face_smile",
                                 width: 36)
                    Text(surface)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .minimumScaleFactor(0.65)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    JournalIconButton(systemName: "speaker.wave.2", label: "朗读单词") {
                        speak(surface)
                    }
                }

                if let example {
                    VStack(alignment: .leading, spacing: 8) {
                        WobblyDivider()
                        Text("来自本文")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.sub)
                        Text(example)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if existing != nil || added {
                    PrimaryButton("已在生词本", sticker: "stickers/check_circle", style: .soft) { dismiss() }
                } else {
                    PrimaryButton("加入生词本", sticker: "stickers/bookmark_pink") { addToVocab() }
                }
            }
            .padding(20)
        }
        .background(JournalBackground())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onDisappear { speech.stopSpeaking(at: .immediate) }
    }

    private func addToVocab() {
        let item = SRSEngine.makeNew(
            surface: surface.lowercased(),
            lemma: app.offline.lookup(surface)?.lemma ?? surface.lowercased(),
            translation: "",
            example: example,
            articleID: articleID
        )
        if app.store.addWord(item) {
            added = true
            app.refresh()
            app.showToast("已收藏 · \(surface)")
        }
    }

    private func speak(_ word: String) {
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: word)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.45
        speech.speak(utterance)
    }
}

struct ArticleWordListSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let words: [ArticleWord]
    let articleID: Int

    var body: some View {
        List {
            ForEach(words.prefix(80), id: \.surface) { word in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 7) {
                            Text(word.surface).font(.headline)
                            TagChip("\(word.freq) 次")
                        }
                    }
                    Spacer(minLength: 4)
                    if app.store.vocabItem(word.surface) != nil {
                        Button {
                            app.store.removeWord(word.surface)
                            app.refresh()
                            app.showToast("已取消收藏 · \(word.surface)")
                        } label: {
                            Label("已收录", systemImage: "checkmark")
                                .font(.caption)
                                .foregroundStyle(Theme.mint)
                                .frame(minHeight: 44)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("取消收藏 \(word.surface)")
                    } else {
                        JournalIconButton(systemName: "plus.circle", label: "收藏 \(word.surface)") {
                            add(word)
                        }
                    }
                }
                .padding(.vertical, 5)
                .listRowBackground(Theme.card.opacity(0.72))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(JournalBackground())
        .navigationTitle("本文词汇")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarLeading) {
                Button("关闭") { dismiss() }
            }
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("批量收藏") { batchAdd() }
                    .font(.subheadline.weight(.semibold))
            }
        }
    }

    private func add(_ word: ArticleWord) {
        let item = SRSEngine.makeNew(surface: word.surface.lowercased(),
                                     lemma: word.lemma,
                                     translation: "",
                                     example: nil,
                                     articleID: articleID)
        if app.store.addWord(item) { app.refresh() }
    }

    private func batchAdd() {
        var added = 0
        for word in words.prefix(40) where app.store.vocabItem(word.surface) == nil {
            let item = SRSEngine.makeNew(surface: word.surface.lowercased(),
                                         lemma: word.lemma,
                                         translation: "",
                                         example: nil,
                                         articleID: articleID)
            if app.store.addWord(item) { added += 1 }
        }
        app.refresh()
        app.showToast("已批量收藏 \(added) 个词")
    }
}
