import SwiftUI
import AVFoundation

/// 单词级速览：显示 ECDICT 释义、音标与例句，支持朗读与加入生词本；不提供整段参考译文。
struct LookupSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let surface: String
    let articleID: Int
    let example: String?

    @State private var added = false
    private let speech = AVSpeechSynthesizer()

    private var lookup: LookupResult? { app.offline.lookup(surface) }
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

                if let lookup {
                    VStack(alignment: .leading, spacing: 6) {
                        WobblyDivider()
                        HStack(spacing: 8) {
                            if !lookup.phonetic.isEmpty {
                                Text(lookup.phonetic).font(.subheadline).foregroundStyle(Theme.sub)
                            }
                            if lookup.bnc > 0 {
                                TagChip("BNC \(lookup.bnc)", tone: .mint)
                            }
                            if lookup.isLemmaForm {
                                TagChip("原型 \(lookup.lemma)", tone: .peach)
                            }
                            Spacer(minLength: 0)
                        }
                        if !lookup.translation.isEmpty {
                            Text(lookup.translation)
                                .font(.body)
                                .foregroundStyle(Theme.ink)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        } else if !lookup.definition.isEmpty {
                            Text(lookup.definition)
                                .font(.subheadline)
                                .foregroundStyle(Theme.ink)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("离线词典暂未收录该词，可自行查证。")
                                .font(.subheadline)
                                .foregroundStyle(Theme.sub)
                        }
                        Text("单词释义来自 ECDICT · 仅供参考")
                            .font(.caption2)
                            .foregroundStyle(Theme.sub)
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
        let lookup = app.offline.lookup(surface)
        let item = SRSEngine.makeNew(
            surface: surface.lowercased(),
            lemma: lookup?.lemma ?? surface.lowercased(),
            translation: lookup?.translation ?? "",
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

    /// 只展示 4 个字母及以上的词，≤3 字母的功能词不列入。
    private var displayWords: [ArticleWord] {
        words.filter { $0.surface.filter(\.isLetter).count > 3 }
    }

    var body: some View {
        List {
            ForEach(displayWords.prefix(80), id: \.surface) { word in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 7) {
                            Text(word.surface).font(.headline)
                            TagChip("\(word.freq) 次")
                        }
                        if let zh = app.offline.lookup(word.surface)?.translation, !zh.isEmpty {
                            Text(zh.replacingOccurrences(of: "\n", with: " · "))
                                .font(.caption)
                                .foregroundStyle(Theme.sub)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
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
                                     translation: app.offline.lookup(word.surface)?.translation ?? "",
                                     example: nil,
                                     articleID: articleID)
        if app.store.addWord(item) { app.refresh() }
    }

    private func batchAdd() {
        var added = 0
        for word in displayWords.prefix(40) where app.store.vocabItem(word.surface) == nil {
            let item = SRSEngine.makeNew(surface: word.surface.lowercased(),
                                         lemma: word.lemma,
                                         translation: app.offline.lookup(word.surface)?.translation ?? "",
                                         example: nil,
                                         articleID: articleID)
            if app.store.addWord(item) { added += 1 }
        }
        app.refresh()
        app.showToast("已批量收藏 \(added) 个词")
    }
}
