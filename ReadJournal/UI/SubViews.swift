import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

// MARK: - 收藏夹

struct FavoritesView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath

    private var articles: [Article] { app.offline.articles(ids: app.store.favoriteIDs()) }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("\(articles.count) 段练段 · 收藏只保存在本机")
                        .font(.subheadline)
                        .foregroundStyle(Theme.sub)
                    Spacer(minLength: 4)
                    DecorSticker(name: app.decor.object(for: "收藏喜欢", pageID: "favorites") ?? "objects/obj_heart_note",
                                 width: 34)
                }

                if articles.isEmpty {
                    JournalEmptyState(title: "还没有收藏练段",
                                      message: "阅读时点击右上角爱心即可收藏。",
                                      face: "emojis/face_pout")
                }

                ForEach(Array(articles.enumerated()), id: \.element.id) { index, article in
                    HandDrawnCard(style: index % 2 == 0 ? .sticky : .cream,
                                  seed: 1610 + article.id, fold: index % 2 == 0) {
                        HStack(spacing: 10) {
                            Button { navPath.wrappedValue.append(Route.reader(article.id)) } label: {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        TagChip(article.tag ?? "阅读", tone: .peach)
                                        Text("\(article.wordCount) 词")
                                            .font(.caption)
                                            .foregroundStyle(Theme.sub)
                                    }
                                    Text(article.title)
                                        .font(.headline)
                                        .foregroundStyle(Theme.ink)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            JournalIconButton(systemName: "heart.fill", label: "取消收藏 \(article.title)") {
                                app.store.toggleFavorite(article.id)
                                app.refresh()
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("收藏夹")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - 已读记录

struct ReadHistoryView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath

    private var records: [ReadRecord] { app.store.readRecords() }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                Text("已读 \(records.count) 段 · 已读练段不再进入每日轮换")
                    .font(.subheadline)
                    .foregroundStyle(Theme.sub)

                if records.isEmpty {
                    JournalEmptyState(title: "还没有阅读记录",
                                      message: "在练段里写下自己的翻译并保存后，会自动记在这里。")
                }

                ForEach(records) { record in
                    if let article = app.offline.article(id: record.articleId) {
                        Button { navPath.wrappedValue.append(Route.reader(article.id)) } label: {
                            HandDrawnCard(style: .cream, seed: 1700 + record.articleId) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        TagChip(String(record.readAt.prefix(10)))
                                        Text(record.seconds > 0
                                             ? "\(article.wordCount) 词 · 累计 \(max(1, record.seconds / 60)) 分钟"
                                             : "\(article.wordCount) 词 · 写过自译")
                                            .font(.caption)
                                            .foregroundStyle(Theme.sub)
                                    }
                                    Text(article.title)
                                        .font(.headline)
                                        .foregroundStyle(Theme.ink)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }

                Label("已读记录只用于推荐去重，不会上传。", systemImage: "lock.shield")
                    .font(.caption)
                    .foregroundStyle(Theme.sub)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
            }
        }
        .navigationTitle("已读记录")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - 本机待办

struct TodosView: View {
    @EnvironmentObject private var app: AppState

    private var todos: [TodoItem] { app.store.todos() }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                HandDrawnCard(style: .mint, seed: 1900) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("仅保存在本机")
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                            Text("未收录词和释义纠错会记在这里，不会上传")
                                .font(.subheadline)
                                .foregroundStyle(Theme.sub)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        DecorSticker(name: "objects/obj_envelope", width: 40)
                    }
                }

                ForEach([TodoKind.missingDefinition, .wrongDefinition], id: \.self) { kind in
                    let group = todos.filter { $0.kind == kind }
                    if !group.isEmpty {
                        JournalSectionTitle(kind.rawValue, detail: "\(group.count) 条", sectionID: "todos_\(kind.rawValue)")
                        ForEach(group) { todo in
                            HandDrawnCard(style: .cream, seed: 1910 + todo.id) {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Text(todo.surface).font(.headline).foregroundStyle(Theme.ink)
                                        DecorSticker(name: kind == .missingDefinition
                                                     ? "emojis/face_question" : "emojis/face_shy_nibble", width: 24)
                                        Spacer()
                                    }
                                    HStack(spacing: 18) {
                                        Button("删除") {
                                            app.store.deleteTodo(id: todo.id)
                                            app.refresh()
                                        }
                                        .frame(minHeight: 44)
                                        Spacer()
                                    }
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(Theme.accent)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }

                if todos.isEmpty {
                    JournalEmptyState(title: "没有待办",
                                      message: "查词遇到未收录或释义有误时，会自动记在这里。",
                                      face: "emojis/face_content")
                }
            }
        }
        .navigationTitle("本机待办")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

// MARK: - 设置与数据

struct SettingsView: View {
    private static let contactEmail = "1095950397@qq.com"

    @EnvironmentObject private var app: AppState
    @State private var decorOn = true
    @State private var notifyOn = true
    @State private var showExport = false
    @State private var showImport = false
    @State private var showNotices = false
    @State private var importedError: String?

    var body: some View {
        Form {
            Section {
                Toggle("手帐装饰", isOn: $decorOn)
                    .onChange(of: decorOn) { value in
                        app.store.setStringSetting("decor_enabled", value ? "1" : "0")
                        app.refresh()
                    }
                Toggle("每日到期提醒", isOn: $notifyOn)
                    .onChange(of: notifyOn) { value in
                        app.store.setStringSetting("notify_enabled", value ? "1" : "0")
                        if value {
                            app.requestNotificationIfNeeded()
                        } else {
                            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
                        }
                    }
                HStack {
                    Label("朗读发音", systemImage: "speaker.wave.2")
                    Spacer()
                    Text("系统离线语音").foregroundStyle(Theme.sub)
                }
            } header: {
                Text("外观与提醒")
            }

            Section {
                Button { showExport = true } label: {
                    Label("导出学习记录", systemImage: "square.and.arrow.up")
                }
                Button { showImport = true } label: {
                    Label("导入学习记录", systemImage: "square.and.arrow.down")
                }
                Button {
                    app.showToast("离线包 v\(app.offline.bundleVersion) · 当前已就绪")
                } label: {
                    Label("离线包版本与迁移", systemImage: "externaldrive")
                }
            } header: {
                Text("数据管理")
            } footer: {
                Text("导出内容包含生词、复习进度、收藏和设置。导入失败不会覆盖现有数据。")
            }

            Section {
                LabeledContent("离线包版本", value: app.offline.bundleVersion)
                LabeledContent("练段", value: "\(app.offline.totalArticleCount()) 段")
                LabeledContent("单词释义", value: "\(app.offline.totalDictionaryCount()) 条 · ECDICT")
                LabeledContent("运行方式", value: "纯本地 · 无网络请求")
                Button { showNotices = true } label: {
                    Label("第三方许可与内容来源", systemImage: "doc.text")
                }
            } header: {
                Text("关于离线包")
            }

            Section {
                Button {
                    UIPasteboard.general.string = Self.contactEmail
                    app.showToast("已复制联系邮箱")
                } label: {
                    Label("复制联系邮箱", systemImage: "doc.on.doc")
                }
                Button {
                    guard let url = URL(string: "mailto:\(Self.contactEmail)?subject=慢译手帐%20反馈") else {
                        return
                    }
                    if UIApplication.shared.canOpenURL(url) {
                        UIApplication.shared.open(url)
                    } else {
                        UIPasteboard.general.string = Self.contactEmail
                        app.showToast("未配置邮件 App，已复制邮箱")
                    }
                } label: {
                    Label("打开邮件反馈", systemImage: "envelope")
                }
            } header: {
                Text("联系与反馈")
            } footer: {
                Text("邮箱：\(Self.contactEmail)。App 完全离线，不会自动发送任何数据；邮件由系统邮件 App 处理，也可以复制邮箱自行发送。")
            }

            if let importedError {
                Section {
                    Text("导入失败：\(importedError)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(JournalBackground())
        .tint(Theme.accent)
        .navigationTitle("设置与数据")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .onAppear {
            decorOn = app.store.stringSetting("decor_enabled", default: "1") == "1"
            notifyOn = app.store.stringSetting("notify_enabled", default: "1") == "1"
        }
        .sheet(isPresented: $showNotices) {
            NavigationStack { ThirdPartyNoticesView() }
        }
        .sheet(isPresented: $showExport) {
            let snapshot = app.store.exportSnapshot(bundleVersion: app.offline.bundleVersion)
            if let data = try? JSONEncoder.prettyEncoded(snapshot) {
                ShareSheet(items: [data])
            } else {
                Text("导出失败").padding()
            }
        }
        .fileImporter(isPresented: $showImport, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url):
                guard url.startAccessingSecurityScopedResource() else { return }
                defer { url.stopAccessingSecurityScopedResource() }
                do {
                    let data = try Data(contentsOf: url)
                    try app.store.importSnapshot(data)
                    importedError = nil
                    app.refresh()
                    app.showToast("导入成功，学习记录已还原")
                } catch {
                    importedError = error.localizedDescription
                }
            case .failure(let error):
                importedError = error.localizedDescription
            }
        }
    }
}

// MARK: - 我的翻译（读者自译，仅存本机）

struct MyTranslationsView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath
    @State private var confirmDelete: UserTranslation?

    private var items: [UserTranslation] { app.store.allUserTranslations() }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                Text("已保存 \(items.count) 段自译 · 只存在这台设备")
                    .font(.subheadline)
                    .foregroundStyle(Theme.sub)

                if items.isEmpty {
                    JournalEmptyState(title: "还没有自己的译文",
                                      message: "做练段时点下方的「自己翻译」，保存后就会出现在这里。",
                                      face: "emojis/face_pout")
                }

                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HandDrawnCard(style: index % 2 == 0 ? .sticky : .cream,
                                  seed: 1900 + item.articleId + item.partOrder) {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                TagChip(app.offline.article(id: item.articleId)?.tag ?? "阅读", tone: .peach)
                                Text("第 \(item.partOrder + 1) 段 · \(String(item.updatedAt.prefix(10)))")
                                    .font(.caption)
                                    .foregroundStyle(Theme.sub)
                                Spacer(minLength: 0)
                                JournalIconButton(systemName: "trash", label: "删除这段译文") {
                                    confirmDelete = item
                                }
                            }
                            if let article = app.offline.article(id: item.articleId) {
                                Button { navPath.wrappedValue.append(Route.reader(article.id)) } label: {
                                    Text(article.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(Theme.ink)
                                        .multilineTextAlignment(.leading)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .buttonStyle(.plain)
                            }
                            Text(item.translation)
                                .font(.body)
                                .foregroundStyle(Theme.ink)
                                .lineSpacing(4)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
        .navigationTitle("我的翻译")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .confirmationDialog("删除这段自译？", isPresented: Binding(
            get: { confirmDelete != nil },
            set: { if !$0 { confirmDelete = nil } }
        ), titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let item = confirmDelete {
                    app.store.deleteUserTranslation(articleID: item.articleId, partOrder: item.partOrder)
                    app.refresh()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后只移除这段译文，不影响阅读与生词记录。")
        }
    }
}

// MARK: - 分享与 JSON 编码辅助

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension JSONEncoder {
    static var prettyEncoded: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func prettyEncoded<T: Encodable>(_ value: T) throws -> Data {
        try prettyEncoded.encode(value)
    }
}

// MARK: - 第三方许可与内容来源

struct ThirdPartyNoticesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 16) {
                HandDrawnCard(style: .cream, seed: 2201) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("内容来源与许可").font(.headline).foregroundStyle(Theme.ink)
                        Text("本 App 的英文练段、单词释义与插图分别来自以下来源，全部离线打包，不联网请求。")
                            .font(.subheadline).foregroundStyle(Theme.sub)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                noticeCard("ECDICT 英汉双解词典数据", """
                来源：https://github.com/skywind3000/ECDICT
                用途：点词时提供单词级中文释义、英文释义、音标与词频；仅收录本 App 练段中出现的词条，不打包整段译文。
                许可：MIT License，Copyright (c) 2025 Linwei
                """, license: """
                MIT License

                Copyright (c) 2025 Linwei

                Permission is hereby granted, free of charge, to any person obtaining a copy
                of this software and associated documentation files (the "Software"), to deal
                in the Software without restriction, including without limitation the rights
                to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
                copies of the Software, and to permit persons to whom the Software is
                furnished to do so, subject to the following conditions:

                The above copyright notice and this permission notice shall be included in all
                copies or substantial portions of the Software.

                THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
                IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
                FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
                AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
                LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
                OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
                SOFTWARE.
                """)
                noticeCard("公版英文原文", """
                来源：Project Gutenberg 公有领域文本（简·奥斯汀、查尔斯·狄更斯作品），已按许可要求移除项目头尾、商标与授权声明，并拆分为 20–120 词独立练段。
                说明：本 App 不提供整段参考译文或译文校对，用户自译内容仅保存在本机。
                """, license: nil)
                noticeCard("插画与贴图", """
                来源：本 App 内 137 张贴纸、装饰与 App 图标均由项目脚本原创绘制，以 CC0-1.0 释出。
                """, license: nil)
                Text("词典释义为单词级参考，不含整段参考译文；如发现释义与环境不符，请以上下文和权威词典为准。")
                    .font(.caption).foregroundStyle(Theme.sub)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
        }
        .navigationTitle("第三方许可")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button("完成") { dismiss() }
            }
        }
    }

    private func noticeCard(_ title: String, _ body: String, license: String?) -> some View {
        HandDrawnCard(style: .white, seed: 2210 + title.count) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                Text(body).font(.caption).foregroundStyle(Theme.sub)
                    .lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                if let license {
                    ScrollView {
                        Text(license)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Theme.sub)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 190)
                    .padding(8)
                    .background(Theme.soft.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
