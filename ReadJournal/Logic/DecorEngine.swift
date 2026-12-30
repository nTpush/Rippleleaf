import Foundation
import UIKit

/// 稳定随机装饰引擎：页面/卡片 ID + 日历日 + 本机偏移作为种子。
/// 功能图标与状态贴纸固定；仅装饰图片按池随机；阅读器正文区不参与随机。
final class DecorEngine {
    let index: AssetIndex?
    let store: LearningStore
    var enabled: Bool { store.stringSetting("decor_enabled", default: "1") == "1" }

    private let cache = NSCache<NSString, UIImage>()

    init(store: LearningStore) {
        self.store = store
        if let url = Bundle.main.url(forResource: "asset_index", withExtension: "json"),
           let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(AssetIndex.self, from: data) {
            self.index = decoded
        } else {
            self.index = nil
        }
    }

    func image(_ name: String) -> UIImage? {
        let key = name as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let root = Bundle.main.resourceURL?.appendingPathComponent("stickers", isDirectory: true) else {
            return nil
        }
        var candidates: [URL] = []
        if name.contains("/") {
            candidates.append(root.appendingPathComponent(name))
            candidates.append(root.appendingPathComponent((name as NSString).lastPathComponent))
        } else {
            candidates.append(root.appendingPathComponent(name))
            for group in ["stickers", "washi", "flowers", "mascots", "papers", "emojis", "objects"] {
                candidates.append(root.appendingPathComponent(group).appendingPathComponent(name))
            }
        }
        let url = candidates.first { FileManager.default.fileExists(atPath: $0.appendingPathExtension("png").path) }?
            .appendingPathExtension("png")
        guard let url, let img = UIImage(contentsOfFile: url.path) else { return nil }
        cache.setObject(img, forKey: key)
        return img
    }

    func names(in group: String) -> [String] {
        index?.groups[group]?.items.map { $0.name } ?? []
    }

    /// 从候选池按稳定种子取一个；同页同一天绝不跳变。
    func pick(pool: [String], slot: String, pageID: String, offset: Int = 0) -> String? {
        guard !pool.isEmpty else { return nil }
        let day = LocalDay.key()
        let pageOffset = store.decorOffset(for: pageID)
        let seed = "\(pageID)|\(slot)|\(day)|\(pageOffset)|\(offset)"
        let idx = Int(StableHash.u64(seed) % UInt64(pool.count))
        return pool[idx]
    }

    func pick(group: String, slot: String, pageID: String, offset: Int = 0) -> String? {
        pick(pool: names(in: group), slot: slot, pageID: pageID, offset: offset)
    }

    /// 状态表情：按 asset_index.state_face_map 取候选池（频率最高的语义固定，候选内稳定随机）。
    func face(for state: String, pageID: String = "global") -> String? {
        guard let raw = index?.stateFaceMap?[state] else { return nil }
        let pool = raw.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        return pick(pool: pool, slot: "face_\(state)", pageID: pageID)
    }

    /// 生活小物：按 asset_index.object_scene_map 取候选池。
    func object(for scene: String, pageID: String) -> String? {
        guard let raw = index?.objectSceneMap?[scene] else { return nil }
        let pool = raw.split(separator: "/").map { $0.trimmingCharacters(in: .whitespaces) }
        return pick(pool: pool, slot: "obj_\(scene)", pageID: pageID)
    }

    /// 数字/统计卡高度 <90pt 一律不放胶带；胶带只用于高卡片且靠角斜贴。
    static func tapeAllowed(cardHeight: CGFloat) -> Bool { cardHeight >= 140 }

    /// 同一卡片同一区域只放一个装饰主体，避免两个物件/表情/花朵贴在一起。
    static func shouldShowSecondaryDecor(primary: Bool) -> Bool { !primary }
}

/// 装饰候选池常量（与 V2 设计稿规则一致）
enum DecorPools {
    /// 功能图标固定，保证识别稳定
    static let tabIcons = [
        "stickers/star_smile",
        "stickers/book_open_yellow",
        "stickers/bookmark_pink",
        "emojis/face_cat_smile"
    ]
    static let heroMascots = ["mascots/mascot_hedgehog_clock", "mascots/mascot_cat_glasses",
                              "mascots/mascot_dino_book", "mascots/mascot_bunny_pencil"]
    static let companionMascots = ["mascots/mascot_seal_heart", "mascots/mascot_sheep",
                                   "mascots/mascot_panda_flower", "mascots/mascot_duck",
                                   "mascots/mascot_hamster_flower"]
    static let reviewMascots = ["mascots/mascot_panda_flower", "mascots/mascot_corgi_bag",
                                "mascots/mascot_penguin_grad", "mascots/mascot_cloud_star"]
    static let heroTapes = ["washi/tape_yellow_dots", "washi/tape_cherries_pink", "washi/tape_rainbow_right", "washi/tape_clouds"]
    static let quoteObjects = ["objects/obj_coffee_cup", "objects/obj_toast", "objects/obj_teapot", "objects/obj_cake"]
    static let rotationObjects = ["objects/obj_calendar", "objects/obj_plant", "objects/obj_lamp", "objects/obj_green_book"]
    static let statObjects = ["objects/obj_notebook", "objects/obj_tape_roll", "objects/obj_calendar"]
    static let readerObjects = ["objects/obj_teapot", "objects/obj_lamp", "objects/obj_green_book", "objects/obj_sandwich"]
    static let headerFlowers = ["flowers/flower_yellow_daisy", "flowers/flower_pink_cosmos",
                                "flowers/flower_blue_forgetmenot", "flowers/flower_white_daisy",
                                "flowers/flower_peach_tulip", "flowers/flower_lilac_bell"]
    static let journalMascots = ["mascots/mascot_bunny_pencil", "mascots/mascot_cat_glasses",
                                 "mascots/mascot_sheep", "mascots/mascot_duck", "mascots/mascot_panda_flower"]
    static let emptyFaces = ["emojis/face_cat_smile", "emojis/face_pout", "emojis/face_shy_nibble", "emojis/face_smile"]
    static let paperBackground = "papers/paper_cream_dot"
}
