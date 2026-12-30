import Foundation

/// 确定性 64 位哈希（FNV-1a 64），用于日历日种子与稳定随机。
enum StableHash {
    static func u64(_ string: String) -> UInt64 {
        var hash: UInt64 = 14695981039346656037
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1099511628211
        }
        return hash
    }

    /// 确定性洗牌：相同 seed 永远得到相同顺序。
    static func shuffled<T>(_ items: [T], seed: String) -> [T] {
        var arr = items
        var state = u64(seed)
        if arr.count > 1 {
            for i in stride(from: arr.count - 1, to: 0, by: -1) {
                state = state &+ 0x9E3779B97F4A7C15
                var z = state
                z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
                z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
                z = z ^ (z >> 31)
                let j = Int(z % UInt64(i + 1))
                arr.swapAt(i, j)
            }
        }
        return arr
    }
}

/// 本地日历日工具，所有轮换与到期判断都基于设备本地日。
enum LocalDay {
    static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }

    static func key(_ date: Date = Date()) -> String {
        let c = calendar
        let comps = c.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 0, comps.month ?? 0, comps.day ?? 0)
    }

    static func date(fromKey key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func addDays(_ days: Int, to date: Date = Date()) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func dayNumber(_ date: Date = Date()) -> Int {
        let anchor = calendar.date(from: DateComponents(year: 2020, month: 1, day: 1)) ?? date
        let start = calendar.startOfDay(for: anchor)
        let cur = calendar.startOfDay(for: date)
        return max(0, calendar.dateComponents([.day], from: start, to: cur).day ?? 0)
    }
}
