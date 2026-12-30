import SwiftUI

struct MyView: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.navigationPath) private var navPath

    private var stats: (new: Int, learning: Int, mastered: Int) { app.store.stats }
    private var companion: String {
        app.decor.pick(pool: DecorPools.companionMascots,
                       slot: "companion", pageID: "my_companion")
            ?? DecorPools.companionMascots[0]
    }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 16) {
                HandDrawnCard(style: .peach, seed: 1500) {
                    HStack(alignment: .center, spacing: 12) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text("自译手帐 · 第 \(max(1, LocalDay.dayNumber() - 358)) 天")
                                .font(.headline)
                                .foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("纯离线 · 数据只存在这台设备")
                                .font(.subheadline)
                                .foregroundStyle(Theme.sub)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .layoutPriority(1)
                        DecorSticker(name: companion, width: 72, rotation: 4)
                    }
                }

                HandDrawnCard(style: .cream, seed: 1501) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 12)], spacing: 12) {
                        JournalStat(value: "\(app.store.todayReadCount())", label: "今日练习 / 段")
                        JournalStat(value: "\(stats.new + stats.learning + stats.mastered)", label: "全部生词")
                        JournalStat(value: "\(app.store.dueWords().count)", label: "待复习", color: Theme.accent)
                    }
                }

                HandDrawnCard(style: .white, seed: 1502,
                              padding: EdgeInsets(top: 4, leading: 12, bottom: 4, trailing: 12)) {
                    VStack(spacing: 0) {
                        menuRow("stickers/heart_card", "收藏夹", "\(app.store.favoriteIDs().count) 段") {
                            navPath.wrappedValue.append(Route.favorites)
                        }
                        Divider()
                        menuRow("stickers/book_pencil", "手帐集", "\(app.store.journalRecords().count) 张") {
                            navPath.wrappedValue.append(Route.journals)
                        }
                        Divider()
                        menuRow("stickers/pencil", "我的翻译", "\(app.store.userTranslationCount()) 段") {
                            navPath.wrappedValue.append(Route.translations)
                        }
                        Divider()
                        menuRow("stickers/doc_list", "已读记录", "\(app.store.readRecords().count) 段") {
                            navPath.wrappedValue.append(Route.history)
                        }
                        Divider()
                        menuRow("stickers/sparkle_card", "设置与数据", "") {
                            navPath.wrappedValue.append(Route.settings)
                        }
                    }
                }

                HandDrawnCard(style: .mint, seed: 1503, fold: true) {
                    VStack(spacing: 10) {
                        PrimaryButton("换只小伙伴", sticker: "stickers/sparkle_card", style: .soft) {
                            app.bumpDecor(for: "my_companion")
                        }
                        Text("当前：\(companionName(companion)) · 仅装饰变化")
                            .font(.caption)
                            .foregroundStyle(Theme.sub)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("我的")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                JournalIconButton(systemName: "gearshape", label: "设置与数据") {
                    navPath.wrappedValue.append(Route.settings)
                }
            }
        }
    }

    private func menuRow(_ sticker: String, _ title: String, _ detail: String,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                DecorSticker(name: sticker, width: 28)
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Theme.ink)
                Spacer()
                if !detail.isEmpty {
                    Text(detail).font(.caption).foregroundStyle(Theme.sub)
                }
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.sub)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func companionName(_ asset: String) -> String {
        let names = [
            "mascot_seal_heart": "小海豹", "mascot_sheep": "小绵羊",
            "mascot_panda_flower": "小熊猫", "mascot_duck": "小鸭子",
            "mascot_hamster_flower": "小仓鼠"
        ]
        return names[asset] ?? "小伙伴"
    }
}
