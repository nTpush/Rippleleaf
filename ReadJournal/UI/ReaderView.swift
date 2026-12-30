import SwiftUI
import AVFoundation
import UIKit

struct ReaderView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath
    let articleID: Int
    let allowedParts: [Int: ClosedRange<Int>]?
    let planTitle: String?
    let planDetail: String?

    init(articleID: Int, allowedParts: [Int: ClosedRange<Int>]? = nil,
         planTitle: String? = nil, planDetail: String? = nil) {
        self.articleID = articleID
        self.allowedParts = allowedParts
        self.planTitle = planTitle
        self.planDetail = planDetail
    }

    init(plan: ReadingPlan) {
        self.articleID = plan.articleID
        self.allowedParts = plan.allowedParts
        self.planTitle = plan.title
        self.planDetail = plan.detail
    }

    @State private var showWordList = false
    @State private var activeWord: WordCard?
    @State private var elapsed = 0
    @State private var timer: Timer?
    private let speech = AVSpeechSynthesizer()

    private var article: Article? { app.offline.article(id: articleID) }
    /// 只展示本次练习指定的独立练段（1–3 段），不存在章内顺序或整章全文。
    private var parts: [ArticlePart] {
        let ids = allowedParts?.keys.sorted() ?? [articleID]
        return ids.compactMap { app.offline.parts(articleID: $0).first }
    }
    /// 当前阅读文本（可见段落）的去重词表与词频，不统计整章未展示的内容。
    private var visibleWords: [ArticleWord] {
        var freq: [String: Int] = [:]
        let pattern = try? NSRegularExpression(pattern: "[A-Za-z]+(?:['’][A-Za-z]+)?")
        for part in parts {
            let ns = part.en as NSString
            let matches = pattern?.matches(in: part.en, range: NSRange(location: 0, length: ns.length)) ?? []
            for m in matches {
                guard let r = Range(m.range, in: part.en) else { continue }
                let surface = String(part.en[r]).lowercased()
                    .replacingOccurrences(of: "’", with: "'")
                    .trimmingCharacters(in: CharacterSet(charactersIn: "'"))
                // 本文词汇只收录 4 个字母及以上的词，≤3 字母的功能词不列入。
                guard surface.filter(\.isLetter).count > 3 else { continue }
                if !surface.isEmpty { freq[surface, default: 0] += 1 }
            }
        }
        return freq.map { surface, count in
            let lookup = app.offline.lookup(surface)
            return ArticleWord(surface: surface,
                               lemma: lookup?.lemma ?? surface,
                               freq: count,
                               translated: lookup != nil)
        }.sorted { $0.freq == $1.freq ? $0.surface < $1.surface : $0.freq > $1.freq }
    }
    private var visibleWordCount: Int { parts.reduce(0) { $0 + $1.tokenCount } }
    private var collectedWords: Set<String> {
        var keys: Set<String> = []
        for item in app.store.allVocab() {
            keys.insert(item.surface.lowercased())
            keys.insert(item.lemma.lowercased())
        }
        for surface in app.store.customDefinitions().keys { keys.insert(surface.lowercased()) }
        return keys
    }
    private var hasEnglishVoice: Bool {
        AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix("en") }
    }

    var body: some View {
        Group {
            if let article {
                ScrollViewReader { _ in
                    ScrollView {
                        LazyVStack(spacing: 14) {
                            articleHeader(article)

                            ForEach(Array(parts.enumerated()), id: \.element.id) { index, part in
                                paragraphCard(part, isFirst: index == 0)
                            }

                            readerEpilogue(article)

                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: 10) {
                                    PrimaryButton("换一段练习", systemImage: "shuffle", style: .ghost) {
                                        openRandomExercise()
                                    }
                                    PrimaryButton("本文词汇 \(visibleWords.count)", style: .soft) {
                                        showWordList = true
                                    }
                                }
                                VStack(spacing: 10) {
                                    PrimaryButton("本文词汇 \(visibleWords.count)", style: .soft) {
                                        showWordList = true
                                    }
                                    PrimaryButton("换一段练习", systemImage: "shuffle", style: .ghost) {
                                        openRandomExercise()
                                    }
                                }
                            }

                            Text("本 App 不提供整段参考译文或译文校对，可复制英文或自己的译文后，自行对照核对")
                                .font(.caption)
                                .foregroundStyle(Theme.sub)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .center)
                                .padding(.top, 2)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .padding(.bottom, 28)
                    }
                    .background(JournalBackground())
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "book.closed")
                        .font(.largeTitle)
                        .foregroundStyle(Theme.accent)
                    Text("练段不存在").font(.headline)
                    Text("请返回练习列表重新选择。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(JournalBackground())
            }
        }
        .navigationTitle(article?.title ?? "自译练习")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if let activeWord {
                WordMeaningCard(
                    item: activeWord,
                    lookup: app.offline.lookup(activeWord.surface),
                    onClose: { self.activeWord = nil },
                    onSpeak: { speak(activeWord.surface) },
                    onToggleCollect: { toggleCollect(activeWord.surface, articleID: activeWord.articleID) }
                )
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: activeWord)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                JournalIconButton(
                    systemName: app.store.isFavorite(articleID) ? "heart.fill" : "heart",
                    label: app.store.isFavorite(articleID) ? "取消收藏" : "收藏练段"
                ) {
                    app.store.toggleFavorite(articleID)
                    app.refresh()
                }
            }
        }
        .sheet(isPresented: $showWordList) {
            NavigationStack {
                ArticleWordListSheet(words: visibleWords, articleID: articleID)
                    .environmentObject(app)
            }
        }
        .onAppear(perform: startTimer)
        .onDisappear {
            stopTimer()
            speech.stopSpeaking(at: .immediate)
        }
    }

    private func articleHeader(_ article: Article) -> some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 8) {
                Text(article.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 8) {
                    if let planTitle {
                        // planDetail 已含「约 N 词」，与右侧词数重复；这里只保留进度信息。
                        let cleaned = (planDetail ?? "")
                            .replacingOccurrences(of: " · 约 \\d+ 词", with: "", options: .regularExpression)
                        TagChip(cleaned.isEmpty ? planTitle : "\(planTitle) · \(cleaned)", tone: .peach)
                    } else {
                        TagChip(article.tag ?? "阅读", tone: .peach)
                    }
                    Text("\(visibleWordCount) 词 · 约 \(max(1, visibleWordCount / 85)) 分钟 · \(parts.count) 段")
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                app.bumpDecor(for: "reader_\(articleID)")
            } label: {
                DecorSticker(
                    name: app.decor.pick(pool: DecorPools.readerObjects,
                                         slot: "reader_obj", pageID: "reader_\(articleID)"),
                    width: 40,
                    rotation: -6
                )
            }
            .buttonStyle(.plain)
            .frame(width: 44, height: 44)
            .accessibilityLabel("换一张阅读贴纸")
        }
    }

    private func readerEpilogue(_ article: Article) -> some View {
        HandDrawnCard(style: .cream, seed: 990 + article.id, fold: true) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("读完，不是告别。")
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    Text(JournalIdea.readerNote)
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(JournalIdea.motto)
                        .font(.system(.headline, design: .serif).weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                DecorSticker(name: "objects/obj_heart_note", width: 38, rotation: 5)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func paragraphCard(_ part: ArticlePart, isFirst: Bool) -> some View {
        let saved = app.store.userTranslation(articleID: part.articleId, partOrder: part.order)
        return HandDrawnCard(style: .white, seed: 800 + part.id) {
            ParagraphSelfTranslationCard(
                part: part,
                db: app.offline,
                collected: collectedWords,
                savedTranslation: saved,
                hasEnglishVoice: hasEnglishVoice,
                onOpenWord: { surface in
                    showWordCard(surface)
                },
                onDoubleTapWord: { surface in
                    toggleCollect(surface, articleID: part.articleId)
                },
                onSave: { text in
                    app.store.saveUserTranslation(articleID: part.articleId,
                                                  partOrder: part.order, translation: text)
                    app.showToast(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                  ? "已清除这段译文" : "已保存到本机")
                },
                onSpeak: { speak(part.en) },
                onCopy: { text, label in
                    UIPasteboard.general.string = text
                    app.showToast("已复制\(label)")
                }
            )
        }
    }

    private func makeWordCard(_ surface: String, isCollected: Bool) -> WordCard {
        WordCard(surface: surface,
                 example: TextTokenizer.exampleSentence(for: surface, in: parts),
                 articleID: articleID,
                 isCollected: isCollected)
    }

    /// 单击只展示单词级释义小卡，不改动生词本。
    private func showWordCard(_ surface: String) {
        let key = surface.lowercased()
        let lookup = app.offline.lookup(key)
        let collected = isWordCollected(key, lemma: lookup?.lemma.lowercased() ?? key)
        activeWord = makeWordCard(surface, isCollected: collected)
    }

    /// 双击收藏 / 取消收藏，并同步底部词义小卡状态。
    private func toggleCollect(_ surface: String, articleID: Int) {
        let key = surface.lowercased()
        let lookup = app.offline.lookup(key)
        let lemma = lookup?.lemma.lowercased() ?? key
        let example = TextTokenizer.exampleSentence(for: surface, in: parts)
        if let existing = app.store.vocabItem(key)
            ?? app.store.allVocab().first(where: { $0.lemma.lowercased() == lemma }) {
            app.store.removeWord(existing.surface)
            app.refresh()
            activeWord = WordCard(surface: surface, example: example,
                                  articleID: articleID, isCollected: false)
            app.showToast("已取消收藏 · \(surface)")
            return
        }
        let item = SRSEngine.makeNew(
            surface: key,
            lemma: lookup?.lemma ?? key,
            translation: lookup?.translation ?? "",
            example: example,
            articleID: articleID
        )
        if app.store.addWord(item) {
            app.refresh()
            activeWord = WordCard(surface: surface, example: example,
                                  articleID: articleID, isCollected: true)
            app.showToast("已收藏 · \(surface)")
        }
    }

    private func isWordCollected(_ key: String, lemma: String) -> Bool {
        collectedWords.contains(key) || collectedWords.contains(lemma)
    }

    private func startTimer() {
        elapsed = 0
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            DispatchQueue.main.async {
                elapsed += 1
                if elapsed == 10 {
                    app.store.markRead(articleID: articleID, seconds: 10)
                    app.refresh()
                }
                if elapsed >= 60 { timer?.invalidate() }
            }
        }
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        if elapsed >= 3 {
            app.store.markRead(articleID: articleID, seconds: elapsed)
            app.refresh()
        }
    }

    private func speak(_ text: String) {
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        utterance.rate = 0.48
        speech.speak(utterance)
    }

    /// 换一段全新的独立练习，不提供「上一篇 / 下一篇」的连续章节浏览。
    private func openRandomExercise() {
        let all = app.offline.articles(minWords: 20, maxWords: 120)
        let excluded = Set(parts.map { $0.articleId })
        guard let next = all.filter({ !excluded.contains($0.id) }).randomElement() else { return }
        navPath.wrappedValue.append(Route.reader(next.id))
    }
}

/// 点词弹出的词义小卡：单词级释义来自 ECDICT，不提供整段参考译文。
struct WordCard: Identifiable, Hashable {
    let surface: String
    let example: String?
    let articleID: Int
    var isCollected: Bool = false
    var id: String { surface.lowercased() }
}

private struct WordMeaningCard: View {
    let item: WordCard
    let lookup: LookupResult?
    let onClose: () -> Void
    let onSpeak: () -> Void
    let onToggleCollect: () -> Void

    private var freqText: String? {
        guard let lookup else { return nil }
        let n = lookup.bnc > 0 ? lookup.bnc : lookup.frq
        guard n > 0 else { return nil }
        return lookup.bnc > 0 ? "BNC \(n)" : "词频 \(n)"
    }

    var body: some View {
        HandDrawnCard(style: .cream, seed: 2440,
                      padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14)) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(item.surface)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .minimumScaleFactor(0.7)
                    if let phonetic = lookup?.phonetic, !phonetic.isEmpty {
                        Text(phonetic)
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                            .lineLimit(1)
                    }
                    if let freqText {
                        TagChip(freqText, tone: .mint)
                    }
                    Spacer(minLength: 4)
                    JournalIconButton(systemName: "speaker.wave.2", label: "朗读 \(item.surface)") {
                        onSpeak()
                    }
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(Theme.sub)
                            .frame(minWidth: 36, minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭词义卡")
                }

                if let lookup, !lookup.translation.isEmpty {
                    Text(lookup.translation)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(3)
                } else if let def = lookup?.definition, !def.isEmpty {
                    Text(def)
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(2)
                } else {
                    Text("离线词典暂未收录该词，可自行查证并记在生词本里。")
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                }

                if let example = item.example, !example.isEmpty {
                    Text(example)
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineLimit(2)
                }

                HStack(spacing: 8) {
                    Text("单词释义来自 ECDICT · 仅供参考")
                        .font(.caption2)
                        .foregroundStyle(Theme.sub)
                    Spacer(minLength: 0)
                    Button {
                        onToggleCollect()
                    } label: {
                        Label(item.isCollected ? "取消收藏" : "双击收藏",
                              systemImage: item.isCollected ? "checkmark.circle.fill" : "plus.circle")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(item.isCollected ? Theme.mint : Theme.accent)
                            .frame(minHeight: 32)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .background(JournalBackground().ignoresSafeArea(edges: .bottom))
    }
}

/// 纯英文段落 + 读者自译区：不提供整段参考译文，由读者自己写翻译并保存到本机。
private struct ParagraphSelfTranslationCard: View {
    let part: ArticlePart
    let db: OfflineDB
    let collected: Set<String>
    let savedTranslation: String?
    let hasEnglishVoice: Bool
    let onOpenWord: (String) -> Void
    let onDoubleTapWord: (String) -> Void
    let onSave: (String) -> Void
    let onSpeak: () -> Void
    let onCopy: (String, String) -> Void

    @State private var editing = false
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var saved: String { savedTranslation ?? "" }

    private var copyEnglishButton: some View {
        Button { onCopy(part.en, "英文") } label: {
            Label("复制英文", systemImage: "doc.on.doc")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var speakButton: some View {
        Button { onSpeak() } label: {
            Label("朗读", systemImage: "speaker.wave.2")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    private var editButton: some View {
        Button {
            draft = saved
            editing = true
        } label: {
            Label(saved.isEmpty ? "自己翻译" : "编辑", systemImage: "pencil")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TappableEnglishText(text: part.en, db: db, collected: collected,
                                onTap: onOpenWord, onDoubleTap: onDoubleTapWord)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            WobblyDivider()

            if editing {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $draft)
                        .font(.body)
                        .foregroundStyle(Theme.ink)
                        .focused($focused)
                        .frame(minHeight: 100)
                        .padding(.horizontal, 10)
                        .padding(.top, 8)
                        .scrollContentBackground(.hidden)
                    if draft.isEmpty {
                        Text("写下你自己的中文翻译…")
                            .font(.body)
                            .foregroundStyle(Theme.sub.opacity(0.75))
                            .padding(.horizontal, 14)
                            .padding(.top, 14)
                            .allowsHitTesting(false)
                    }
                }
                .background(Theme.soft.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke, lineWidth: 1))

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        PrimaryButton("保存译文", systemImage: "checkmark", style: .solid) { commit() }
                        PrimaryButton("取消", style: .ghost) { cancel() }
                    }
                    VStack(spacing: 8) {
                        PrimaryButton("保存译文", systemImage: "checkmark", style: .solid) { commit() }
                        PrimaryButton("取消", style: .ghost) { cancel() }
                    }
                }
            } else {
                if !saved.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            Text("我的翻译")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Theme.accent)
                            Spacer(minLength: 0)
                            Button { onCopy(saved, "自己的译文") } label: {
                                Label("复制译文", systemImage: "doc.on.doc")
                                    .font(.caption)
                                    .foregroundStyle(Theme.accent)
                                    .frame(minHeight: 32)
                            }
                            .buttonStyle(.plain)
                            Button { onSave("") } label: {
                                Label("清除", systemImage: "trash")
                                    .font(.caption)
                                    .foregroundStyle(Theme.sub)
                                    .frame(minHeight: 32)
                            }
                            .buttonStyle(.plain)
                        }
                        Text(saved)
                            .font(.body)
                            .foregroundStyle(Theme.ink)
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(12)
                    .background(Theme.soft.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.stroke.opacity(0.8), lineWidth: 1))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Text("单击看释义 · 双击收藏 / 取消 · 下划线为已收生词")
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        copyEnglishButton
                        if hasEnglishVoice { speakButton }
                        editButton
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("单击看释义 · 双击收藏 / 取消 · 下划线为已收生词")
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                            .fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 10) {
                            copyEnglishButton
                            Spacer(minLength: 4)
                            if hasEnglishVoice { speakButton }
                            editButton
                        }
                    }
                }
            }
        }
    }

    private func commit() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
        onSave(draft)
        editing = false
    }

    private func cancel() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
        editing = false
    }
}
