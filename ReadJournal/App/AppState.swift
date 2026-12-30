import Foundation
import SwiftUI
import UserNotifications

/// 全局只读数据、学习记录与装饰引擎；纯本地运行。
final class AppState: ObservableObject {
    let offline: OfflineDB
    let store: LearningStore
    let decor: DecorEngine

    @Published var selectedTab: Int = 0
    @Published var todayVersion: Int = 0
    @Published var toast: String?
    @Published var undoVocab: VocabItem?
    @Published var tabBadge: Int = 0

    init() {
        do {
            offline = try OfflineDB()
            store = try LearningStore()
        } catch {
            fatalError("离线包初始化失败：\(error.localizedDescription)")
        }
        decor = DecorEngine(store: store)
        refresh()
        requestNotificationIfNeeded()
    }

    var dayKey: String { LocalDay.key() }

    func refresh() {
        tabBadge = store.dueWords().count
        todayVersion += 1
    }

    func showToast(_ message: String) {
        withAnimation { toast = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
            withAnimation { self?.toast = nil }
        }
    }

    func offerUndoRemove(_ item: VocabItem) {
        undoVocab = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            if self?.undoVocab?.surface == item.surface { self?.undoVocab = nil }
        }
    }

    func performUndoRemove() {
        guard let item = undoVocab else { return }
        store.addWord(item)
        undoVocab = nil
        refresh()
        showToast("已撤销移除 · \(item.surface)")
    }

    func shuffleInstantGroup() {
        _ = store.bumpIntSetting("manual_offset")
        refresh()
    }

    func bumpCompanion() {
        let next = store.bumpDecorOffset(for: "my_companion")
        let count = DecorPools.companionMascots.count
        store.setStringSetting("companion_index", "\((store.intSetting("companion_index") + 1) % count)")
        showToast("换了一只新小伙伴 · \(next)")
    }

    /// 手动换某个场景的随机贴图；同一场景当天稳定，点按后才切换。
    func bumpDecor(for pageID: String) {
        _ = store.bumpDecorOffset(for: pageID)
        refresh()
    }

    func requestNotificationIfNeeded() {
        guard store.stringSetting("notify_enabled", default: "1") == "1" else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        scheduleDailyNotification()
    }

    func scheduleDailyNotification() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let content = UNMutableNotificationContent()
        content.title = "一页回响"
        let due = store.dueWords().count
        content.body = due > 0 ? "今天有 \(due) 个词到期，来复习一下吧" : "今天还没练英文，挑一段来翻译吧"
        content.sound = .default
        var comps = DateComponents()
        comps.hour = 9
        comps.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: true)
        let request = UNNotificationRequest(identifier: "daily_due", content: content, trigger: trigger)
        center.add(request) { _ in }
    }
}
