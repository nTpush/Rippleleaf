import SwiftUI

// MARK: - 小手帐数据准备

/// 打开小手帐预览所需的输入：练段 + 日期（手帐集回看旧卡时用记录里的日期）。
struct JournalPreviewInput: Identifiable {
    let id = UUID()
    let articleID: Int
    let dateKey: String
    var fromCollection: Bool = false
    /// 计划摘录当日所选练段；未提供时取该练段前 200 词。
    var allowedParts: [Int: ClosedRange<Int>]? = nil
}

/// 正文摘录：按英文词数截取，词边界截断，超出以「…」收尾。
enum JournalExcerpt {
    static func make(from parts: [ArticlePart], maxWords: Int = 200) -> (text: String, words: Int, truncated: Bool) {
        let full = parts.map(\.en).joined(separator: " ")
        let tokens = full.split(whereSeparator: { $0.isWhitespace })
        let shown = min(maxWords, tokens.count)
        var text = tokens.prefix(shown).joined(separator: " ")
        let truncated = tokens.count > shown
        if truncated { text += "…" }
        return (text, shown, truncated)
    }
}

/// 手帐小卡的日期文案：yyyy-MM-dd → 「M月d日 · 周X」。
enum JournalDateText {
    static func display(for dateKey: String) -> String {
        guard let date = LocalDay.date(fromKey: dateKey) else { return dateKey }
        let comps = LocalDay.calendar.dateComponents([.month, .day, .weekday], from: date)
        let weekdays = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        let weekday = weekdays[max(0, min(6, (comps.weekday ?? 1) - 1))]
        return "\(comps.month ?? 0)月\(comps.day ?? 0)日 · \(weekday)"
    }
}

/// 词卡短释义：取第一个分号/逗号前的词性义项，超长截断。
enum JournalText {
    static func shortMeaning(_ translation: String, limit: Int = 12) -> String {
        let head = translation.split(whereSeparator: { ",，；;。".contains($0) })
            .first.map(String.init) ?? translation
        let trimmed = head.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.count > limit { return String(trimmed.prefix(limit)) + "…" }
        return trimmed
    }
}

/// 手帐分隔线：虚线，渲染进导出图片。
struct JournalDashedLine: View {
    var body: some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: size.width, y: 0))
            context.stroke(path, with: .color(Theme.line),
                           style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

// MARK: - 小手帐卡片（预览与导出共用，所见即所得）

struct JournalCardView: View {
    @EnvironmentObject private var app: AppState
    let article: Article
    let excerpt: String
    let excerptWordCount: Int
    let translation: String
    let dateText: String
    let firstLabel: String
    let words: [VocabItem]

    private var flower: String? {
        app.decor.pick(pool: DecorPools.headerFlowers, slot: "flower", pageID: "journal_card")
    }
    private var mascot: String? {
        app.decor.pick(pool: DecorPools.journalMascots, slot: "mascot", pageID: "journal_card")
    }

    var body: some View {
        HandDrawnCard(style: .sticky, seed: 9000 + article.id, fold: true,
                      padding: EdgeInsets(top: 22, leading: 20, bottom: 18, trailing: 20)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Text("\(dateText) · \(firstLabel)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.sub)
                    Spacer(minLength: 6)
                    DecorSticker(name: flower, width: 30)
                }

                HStack(alignment: .center, spacing: 8) {
                    DecorSticker(name: "stickers/book_open_yellow", width: 22)
                    Text(article.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("\(article.tag ?? "阅读") · 本段 \(article.wordCount) 词 · 摘录 \(excerptWordCount) 词")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.sub)

                JournalDashedLine()

                Text(excerpt)
                    .font(.system(size: 12.5, design: .serif))
                    .lineSpacing(5)
                    .foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    JournalDashedLine()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("我的翻译")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                        Text(translation)
                            .font(.system(size: 12.5))
                            .lineSpacing(5)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.mintBg, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(Theme.stroke.opacity(0.7), lineWidth: 1))
                }

                if !words.isEmpty {
                    JournalDashedLine()
                    Text("从这段收的词")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.ink)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 8)],
                              alignment: .leading, spacing: 8) {
                        ForEach(words) { word in
                            Text(word.surface)
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.ink)
                                .lineLimit(1)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Color.white.opacity(0.85),
                                            in: RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8)
                                    .stroke(Theme.stroke.opacity(0.8), lineWidth: 1))
                        }
                    }
                }

                JournalDashedLine()

                HStack(alignment: .bottom, spacing: 10) {
                    Text("恋恋不忘，\n必有回响。")
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .lineSpacing(3)
                        .foregroundStyle(Theme.accent)
                    Spacer(minLength: 8)
                    DecorSticker(name: mascot, width: 62)
                }
            }
        }
    }
}

// MARK: - 单词树版式（用今日手帐摘录里的词拼成一棵树）

enum JournalWordTree {
    struct Node: Identifiable, Hashable {
        let surface: String
        var id: String { surface }
    }

    struct Placement {
        let x: CGFloat
        let y: CGFloat
        let width: CGFloat
        let height: CGFloat
        let fontSize: CGFloat
        let rotation: Double
        let colorIndex: Int
    }

    struct Decoration: Identifiable {
        let id: Int
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let kind: Int
        let opacity: CGFloat
    }

    /// 1 + 2 + 3 + 4×5 = 26 个词位，按词频从高到低自上而下排布。
    static let rowCounts = [1, 2, 3, 4, 4, 4, 4, 4]
    static let maxWords = rowCounts.reduce(0, +)
    static let canvasWidth: CGFloat = 320
    static let canvasHeight: CGFloat = 404

    static func halfWidth(forRow row: Int) -> CGFloat {
        min(148, 22 + CGFloat(row) * 22)
    }

    /// 从手帐英文摘录提取词面：去重、按字母数过滤 ≤3、按频次降序取 26 个。
    /// 单词树只展示英文，不读取或展示词典中文释义；上层放短词，贴合尖树冠。
    static func nodes(from excerpt: String, seed: Int = 0) -> [Node] {
        var order: [String] = []
        var freq: [String: Int] = [:]
        for raw in excerpt.split(whereSeparator: { !$0.isLetter && $0 != "'" && $0 != "’" }) {
            let key = raw.lowercased()
                .replacingOccurrences(of: "’", with: "'")
                .trimmingCharacters(in: CharacterSet(charactersIn: "'"))
            guard key.filter(\.isLetter).count >= 4 else { continue }
            if freq[key] == nil { order.append(key) }
            freq[key, default: 0] += 1
        }
        let picked = order.sorted { a, b in
            let fa = freq[a] ?? 0, fb = freq[b] ?? 0
            if fa != fb { return fa > fb }
            return (order.firstIndex(of: a) ?? 0) < (order.firstIndex(of: b) ?? 0)
        }.prefix(maxWords)
        return picked.enumerated().sorted { a, b in
            let la = a.element.count, lb = b.element.count
            if la != lb { return la < lb }
            return random(seed: seed, index: a.offset, channel: 5)
                < random(seed: seed, index: b.offset, channel: 5)
        }.map { Node(surface: $0.element) }
    }

    private static func random(seed: Int, index: Int, channel: Int) -> CGFloat {
        let hash = StableHash.u64("word-tree|\(seed)|\(index)|\(channel)")
        return CGFloat(hash % 10_000) / 10_000
    }

    /// 尖树冠在任意高度的半宽，用于文字与小装饰的安全边界。
    static func outlineHalf(at y: CGFloat) -> CGFloat {
        if y <= 26 { return 0 }
        for row in 0..<rowCounts.count {
            let base = 58 + CGFloat(row) * 38
            let innerY = base - 14
            let outerY = base + 14
            let innerHalf = halfWidth(forRow: row) - 6
            let outerHalf = halfWidth(forRow: row) + 8
            if y <= outerY {
                let t = (y - innerY) / (outerY - innerY)
                return innerHalf + t * (outerHalf - innerHalf)
            }
            if row + 1 < rowCounts.count {
                let nextInnerY = 58 + CGFloat(row + 1) * 38 - 14
                let nextInnerHalf = halfWidth(forRow: row + 1) - 6
                if y <= nextInnerY {
                    let t = (y - outerY) / (nextInnerY - outerY)
                    return outerHalf + t * (nextInnerHalf - outerHalf)
                }
            }
        }
        return 150
    }

    private static func staggerAmplitude(row: Int) -> CGFloat {
        row == 0 ? 5 : (row == 1 ? 8 : 11)
    }

    /// 同一篇练段使用稳定随机布局：词宽参与排版，高低交错但仍自动避让重合与树线；
    /// 字号、颜色、倾角与错落共同营造手帐贴纸感，预览和导出完全一致。
    static func placements(for nodes: [Node], seed: Int) -> [Placement] {
        var result: [Placement] = []
        var nodeIndex = 0
        let centerX = canvasWidth / 2

        for (row, count) in rowCounts.enumerated() {
            let end = min(nodeIndex + count, nodes.count)
            guard nodeIndex < end else { break }
            let indices = Array(nodeIndex..<end)
            let baseFonts = indices.map { 11.0 + random(seed: seed, index: $0, channel: 0) * 2.5 }
            let naturalWidths = indices.enumerated().map { offset, index in
                let length = CGFloat(nodes[index].surface.count)
                return max(28, length * baseFonts[offset] * 0.58 + 7)
            }
            let gap: CGFloat = 5
            let half = halfWidth(forRow: row)
            // 与尖树冠同步收窄，并预留斜边与旋转余量。
            let left = centerX - half + 7
            let right = centerX + half - 7
            let available = right - left
            let gaps = gap * CGFloat(max(0, indices.count - 1))
            let naturalTotal = naturalWidths.reduce(0, +) + gaps
            let fit = min(1, (available - 2) / max(1, naturalTotal))
            let widths = naturalWidths.map { $0 * fit }
            let rowWidth = widths.reduce(0, +) + gaps
            let slack = max(0, available - rowWidth)
            var cursor = centerX - rowWidth / 2
            // 整行同步轻微横移，保留随机感，同时不会让相邻单词挤到一起。
            let rowShift = (random(seed: seed, index: indices[0], channel: 1) - 0.5) * min(14, slack)
            let baseY = 61 + CGFloat(row) * 38
            let amplitude = staggerAmplitude(row: row)

            for (offset, index) in indices.enumerated() {
                let width = widths[offset]
                let height = baseFonts[offset] + 6
                let baseX = cursor + width / 2 + rowShift
                let x = min(right - width / 2, max(left + width / 2, baseX))
                let rotation = Double((random(seed: seed, index: index, channel: 3) - 0.5) * 16)
                let colorIndex = Int(random(seed: seed, index: index, channel: 4) * 5) % 5
                let sign: CGFloat = ((offset + row) % 2 == 0) ? -1 : 1
                let magnitude = amplitude * (0.72 + random(seed: seed, index: index, channel: 2) * 0.28)
                let desiredY = baseY + sign * magnitude

                // 从期望位置向外找不碰树线、不碰已放单词的位置。
                var chosenY = baseY
                for delta in [CGFloat(0), 2, -2, 4, -4, 6, -6, 8, -8, 10, -10, 12, -12] {
                    let candidate = desiredY + delta
                    guard candidate >= baseY - amplitude - 1,
                          candidate <= baseY + amplitude + 1 else { continue }
                    let safeHalf = min(outlineHalf(at: candidate - height / 2),
                                       outlineHalf(at: candidate + height / 2)) - 3
                    guard x - width / 2 >= centerX - safeHalf,
                          x + width / 2 <= centerX + safeHalf else { continue }
                    let collides = result.contains { other in
                        abs(x - other.x) < (width + other.width) / 2 + 2 &&
                        abs(candidate - other.y) < (height + other.height) / 2 + 4
                    }
                    if !collides {
                        chosenY = candidate
                        break
                    }
                }
                result.append(Placement(x: x, y: chosenY, width: width, height: height,
                                        fontSize: baseFonts[offset], rotation: rotation,
                                        colorIndex: colorIndex))
                cursor += width + gap
            }
            nodeIndex = end
        }
        return result
    }

    /// 在词间留白生成 4–5 枚极小的星点/圆点/小叶，自动避让单词、树线与彼此。
    static func decorations(for placements: [Placement], seed: Int) -> [Decoration] {
        var candidates: [(x: CGFloat, y: CGFloat, rank: CGFloat)] = []
        let centerX = canvasWidth / 2
        for band in 0..<(rowCounts.count - 1) {
            let baseY = 77 + CGFloat(band) * 38
            for phase in 0..<2 {
                for slot in 0..<5 {
                    let id = band * 10 + phase * 5 + slot
                    let y = baseY + (phase == 0 ? -4 : 5)
                        + (random(seed: seed, index: id, channel: 8) - 0.5) * 5
                    let safeHalf = outlineHalf(at: y) - 12
                    guard safeHalf > 10 else { continue }
                    let factor = CGFloat(slot - 2) * 0.30
                    let x = centerX + factor * safeHalf
                    let rank = random(seed: seed, index: id, channel: 9)
                    candidates.append((x, y, rank))
                }
            }
        }
        var chosen: [Decoration] = []
        for (id, candidate) in candidates.sorted(by: { $0.rank < $1.rank }).enumerated() {
            if chosen.count >= 5 { break }
            let size: CGFloat = 4.0 + random(seed: seed, index: id, channel: 10) * 2.4
            let clearOfWords = placements.allSatisfy { p in
                abs(candidate.x - p.x) > p.width / 2 + size + 3 ||
                abs(candidate.y - p.y) > p.height / 2 + size + 3
            }
            let clearOfDecorations = chosen.allSatisfy {
                hypot($0.x - candidate.x, $0.y - candidate.y) > 28
            }
            guard clearOfWords, clearOfDecorations else { continue }
            chosen.append(Decoration(id: chosen.count, x: candidate.x, y: candidate.y,
                                     size: size, kind: id % 4,
                                     opacity: 0.52 + random(seed: seed, index: id, channel: 11) * 0.16))
        }
        return chosen
    }

    static func ink(for placement: Placement) -> Color {
        switch placement.colorIndex {
        case 0: return Theme.ink
        case 1: return Theme.mint
        case 2: return Theme.accent
        case 3: return Theme.lav
        default: return Color(red: 0.57, green: 0.43, blue: 0.20)
        }
    }
}

struct JournalTreeCardView: View {
    @EnvironmentObject private var app: AppState
    let article: Article
    let excerptWordCount: Int
    let translation: String
    let dateText: String
    let firstLabel: String
    let nodes: [JournalWordTree.Node]

    private var flower: String? {
        app.decor.pick(pool: DecorPools.headerFlowers, slot: "flower", pageID: "journal_card")
    }
    private var mascot: String? {
        app.decor.pick(pool: DecorPools.journalMascots, slot: "mascot", pageID: "journal_card")
    }

    var body: some View {
        HandDrawnCard(style: .stickyMint, seed: 9800 + article.id, fold: true,
                      padding: EdgeInsets(top: 22, leading: 20, bottom: 18, trailing: 20)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 10) {
                    Text("\(dateText) · \(firstLabel)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Theme.sub)
                    Spacer(minLength: 6)
                    DecorSticker(name: flower, width: 30)
                }

                HStack(alignment: .center, spacing: 8) {
                    DecorSticker(name: "stickers/book_open_yellow", width: 22)
                    Text(article.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Theme.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("单词树 · 摘录 \(excerptWordCount) 词 · 取 \(nodes.count) 个词")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.sub)

                JournalDashedLine()

                ZStack(alignment: .topLeading) {
                    let placements = JournalWordTree.placements(for: nodes, seed: article.id)
                    let decorations = JournalWordTree.decorations(for: placements, seed: article.id)
                    treeOutline
                    wordTreeDecorations(decorations)
                    DecorSticker(name: "stickers/star_smile", width: 22)
                        .position(x: JournalWordTree.canvasWidth / 2, y: 14)
                    ForEach(Array(nodes.enumerated()), id: \.element.id) { index, node in
                        let placement = placements[index]
                        Text(node.surface)
                            .font(.system(size: placement.fontSize, weight: .semibold, design: .rounded))
                            .foregroundStyle(JournalWordTree.ink(for: placement))
                            .lineLimit(1)
                            .minimumScaleFactor(0.5)
                            .frame(width: placement.width)
                            .rotationEffect(.degrees(placement.rotation))
                            .position(x: placement.x, y: placement.y)
                    }
                    Text("\(nodes.count) words")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.sub)
                        .position(x: JournalWordTree.canvasWidth / 2, y: 370)
                }
                .frame(width: JournalWordTree.canvasWidth,
                       height: JournalWordTree.canvasHeight)

                if !translation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    JournalDashedLine()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("我的翻译")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.mint)
                        Text(translation)
                            .font(.system(size: 12.5))
                            .lineSpacing(5)
                            .foregroundStyle(Theme.ink)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.mintBg, in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(Theme.stroke.opacity(0.7), lineWidth: 1))
                }

                JournalDashedLine()

                HStack(alignment: .bottom, spacing: 10) {
                    Text("恋恋不忘，\n必有回响。")
                        .font(.system(size: 13, weight: .semibold, design: .serif))
                        .lineSpacing(3)
                        .foregroundStyle(Theme.accent)
                    Spacer(minLength: 8)
                    DecorSticker(name: mascot, width: 62)
                }
            }
        }
    }

    /// 松枝轮廓与树干：所有边线留在画布内，文字安全区与树线分开。
    private var treeOutline: some View {
        Canvas { context, _ in
            let cx = JournalWordTree.canvasWidth / 2
            let bottomY: CGFloat = 346
            let edge: CGFloat = 150
            var left = Path()
            left.move(to: CGPoint(x: cx, y: 26))
            for row in 0..<JournalWordTree.rowCounts.count {
                let half = JournalWordTree.halfWidth(forRow: row)
                let y = 58 + CGFloat(row) * 38
                left.addLine(to: CGPoint(x: cx - half + 6, y: y - 14))
                left.addLine(to: CGPoint(x: cx - half - 8, y: y + 14))
            }
            left.addLine(to: CGPoint(x: cx - edge, y: bottomY))

            var right = Path()
            right.move(to: CGPoint(x: cx, y: 26))
            for row in 0..<JournalWordTree.rowCounts.count {
                let half = JournalWordTree.halfWidth(forRow: row)
                let y = 58 + CGFloat(row) * 38
                right.addLine(to: CGPoint(x: cx + half - 6, y: y - 14))
                right.addLine(to: CGPoint(x: cx + half + 8, y: y + 14))
            }
            right.addLine(to: CGPoint(x: cx + edge, y: bottomY))

            var bottom = Path()
            bottom.move(to: CGPoint(x: cx - edge, y: bottomY))
            for i in 0..<8 {
                let x0 = cx - edge + CGFloat(i) * (2 * edge / 8)
                let x1 = cx - edge + CGFloat(i + 1) * (2 * edge / 8)
                bottom.addQuadCurve(to: CGPoint(x: x1, y: bottomY),
                                    control: CGPoint(x: (x0 + x1) / 2, y: bottomY + (i % 2 == 0 ? 10 : -6)))
            }

            // 树干从波浪底边后方延伸；顶边不重复描线，避免与波浪线互压。
            var trunkFill = Path()
            trunkFill.move(to: CGPoint(x: cx - 20, y: bottomY - 4))
            trunkFill.addLine(to: CGPoint(x: cx - 28, y: 390))
            trunkFill.addQuadCurve(to: CGPoint(x: cx + 28, y: 390),
                                   control: CGPoint(x: cx, y: 398))
            trunkFill.addLine(to: CGPoint(x: cx + 20, y: bottomY - 4))
            trunkFill.closeSubpath()
            var trunkEdge = Path()
            trunkEdge.move(to: CGPoint(x: cx - 20, y: bottomY - 4))
            trunkEdge.addLine(to: CGPoint(x: cx - 28, y: 390))
            trunkEdge.addQuadCurve(to: CGPoint(x: cx + 28, y: 390),
                                   control: CGPoint(x: cx, y: 398))
            trunkEdge.addLine(to: CGPoint(x: cx + 20, y: bottomY - 4))

            let style = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
            context.fill(trunkFill, with: .color(Theme.accent.opacity(0.14)))
            context.stroke(left, with: .color(Theme.mint), style: style)
            context.stroke(right, with: .color(Theme.mint), style: style)
            context.stroke(trunkEdge, with: .color(Theme.accent.opacity(0.75)), style: style)
            context.stroke(bottom, with: .color(Theme.mint), style: style)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 词间零星星点：四角微光、小圆点、小叶与五角星，低透明度不抢英文。
    private func wordTreeDecorations(_ decorations: [JournalWordTree.Decoration]) -> some View {
        Canvas { context, _ in
            for d in decorations {
                let color: Color
                switch d.kind {
                case 0: color = Theme.butter
                case 1: color = Theme.accent
                case 2: color = Theme.mint
                default: color = Theme.lav
                }
                let tint = color.opacity(d.opacity)
                let s = d.size
                if d.kind == 1 {
                    context.fill(Path(ellipseIn: CGRect(x: d.x - s * 0.42,
                                                        y: d.y - s * 0.42,
                                                        width: s * 0.84,
                                                        height: s * 0.84)),
                                 with: .color(tint))
                } else if d.kind == 2 {
                    var leaf = Path()
                    leaf.move(to: CGPoint(x: d.x - s, y: d.y))
                    leaf.addQuadCurve(to: CGPoint(x: d.x + s, y: d.y),
                                      control: CGPoint(x: d.x, y: d.y - s * 0.95))
                    leaf.addQuadCurve(to: CGPoint(x: d.x - s, y: d.y),
                                      control: CGPoint(x: d.x, y: d.y + s * 0.95))
                    context.fill(leaf, with: .color(tint))
                } else if d.kind == 3 {
                    var star = Path()
                    for i in 0..<10 {
                        let angle = -CGFloat.pi / 2 + CGFloat(i) * CGFloat.pi / 5
                        let r = (i % 2 == 0) ? s * 1.1 : s * 0.48
                        let point = CGPoint(x: d.x + cos(angle) * r, y: d.y + sin(angle) * r)
                        if i == 0 { star.move(to: point) } else { star.addLine(to: point) }
                    }
                    star.closeSubpath()
                    context.fill(star, with: .color(tint))
                } else {
                    var sparkle = Path()
                    sparkle.move(to: CGPoint(x: d.x, y: d.y - s * 1.25))
                    sparkle.addQuadCurve(to: CGPoint(x: d.x + s * 1.25, y: d.y),
                                         control: CGPoint(x: d.x, y: d.y))
                    sparkle.addQuadCurve(to: CGPoint(x: d.x, y: d.y + s * 1.25),
                                         control: CGPoint(x: d.x, y: d.y))
                    sparkle.addQuadCurve(to: CGPoint(x: d.x - s * 1.25, y: d.y),
                                         control: CGPoint(x: d.x, y: d.y))
                    sparkle.addQuadCurve(to: CGPoint(x: d.x, y: d.y - s * 1.25),
                                         control: CGPoint(x: d.x, y: d.y))
                    context.fill(sparkle, with: .color(tint))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

// MARK: - 小手帐预览弹层

struct JournalPreviewSheet: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    let input: JournalPreviewInput

    @State private var shareImage: UIImage?
    @State private var isSharing = false
    @State private var style: JournalStyle = .card

    private enum JournalStyle: String, CaseIterable {
        case card = "手帐卡"
        case tree = "单词树"
    }

    private var article: Article? { app.offline.article(id: input.articleID) }
    private var selectedParts: [ArticlePart] {
        let all = app.offline.parts(articleID: input.articleID)
        if let allowed = input.allowedParts?[input.articleID] {
            let filtered = all.filter { allowed.contains($0.order) }
            return filtered.isEmpty ? all : filtered
        }
        return all
    }
    private var excerptInfo: (text: String, words: Int, truncated: Bool) {
        JournalExcerpt.make(from: selectedParts, maxWords: 200)
    }
    /// 手帐中展示读者自己保存的中文译文；手帐集回看时优先用生成当时的快照。
    private var translationText: String {
        if input.fromCollection, let record = matchingRecord,
           let snapshot = record.translation, !snapshot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return snapshot
        }
        return selectedParts.compactMap { part in
            let text = app.store.userTranslation(articleID: part.articleId, partOrder: part.order)?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return text.isEmpty ? nil : text
        }.joined(separator: "\n")
    }
    private var collectedWords: [VocabItem] {
        app.store.vocab(fromArticleID: input.articleID, on: input.dateKey, limit: 3)
    }
    private var treeNodes: [JournalWordTree.Node] {
        JournalWordTree.nodes(from: excerptInfo.text, seed: input.articleID)
    }
    private var firstLabel: String {
        input.dateKey == LocalDay.key() ? "今日第一段" : "当天第一段"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if let article {
                        if style == .tree {
                            JournalTreeCardView(article: article,
                                                excerptWordCount: excerptInfo.words,
                                                translation: translationText,
                                                dateText: JournalDateText.display(for: input.dateKey),
                                                firstLabel: firstLabel,
                                                nodes: treeNodes)
                                .frame(maxWidth: 340)
                        } else {
                            JournalCardView(article: article,
                                            excerpt: excerptInfo.text,
                                            excerptWordCount: excerptInfo.words,
                                            translation: translationText,
                                            dateText: JournalDateText.display(for: input.dateKey),
                                            firstLabel: firstLabel,
                                            words: collectedWords)
                                .frame(maxWidth: 340)
                        }
                        actions(article: article)
                    } else {
                        JournalEmptyState(title: "找不到这段练习",
                                          message: "它可能不在当前离线包里，请回到手帐集换一张。")
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
            }
            .background(JournalBackground())
            .navigationTitle("小手帐预览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .sheet(isPresented: $isSharing) {
                if let shareImage {
                    ShareSheet(items: [shareImage])
                }
            }
        }
        .onAppear {
            // 从手帐集回看时还原当时的贴纸组合。
            if input.fromCollection, let record = matchingRecord {
                app.store.setDecorOffset(record.decorIndex, for: "journal_card")
            }
        }
    }

    private var matchingRecord: JournalRecord? {
        app.store.journalRecords().first {
            $0.articleId == input.articleID && $0.dateKey == input.dateKey
        }
    }

    private func actions(article: Article) -> some View {
        VStack(spacing: 10) {
            Picker("版式", selection: $style) {
                ForEach(JournalStyle.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 340)
            PrimaryButton("存到相册", sticker: "stickers/sparkle_card") {
                save(article: article)
            }
            .frame(maxWidth: 340)
            PrimaryButton("换一张贴纸", style: .soft) {
                app.bumpDecor(for: "journal_card")
            }
            .frame(maxWidth: 340)
            Text("点「存到相册」后在系统面板里选择「存储图像」")
                .font(.caption)
                .foregroundStyle(Theme.sub)
        }
    }

    /// 渲染卡片为 3 倍图并写入手帐集记录，然后调起系统分享面板。
    @MainActor
    private func save(article: Article) {
        let rendered = renderImage(article: article)
        guard let image = rendered else {
            app.showToast("生成失败，请重试")
            return
        }
        app.store.addJournalRecord(articleID: article.id,
                                   dateKey: input.dateKey,
                                   decorIndex: app.store.decorOffset(for: "journal_card"),
                                   excerptWords: excerptInfo.words,
                                   translation: translationText)
        app.refresh()
        shareImage = image
        isSharing = true
    }

    /// 导出用卡片：固定 360pt 宽、3 倍分辨率（1080 宽），带一圈奶油纸边。
    @MainActor
    private func renderImage(article: Article) -> UIImage? {
        let content: AnyView
        if style == .tree {
            content = AnyView(JournalTreeCardView(article: article,
                                                  excerptWordCount: excerptInfo.words,
                                                  translation: translationText,
                                                  dateText: JournalDateText.display(for: input.dateKey),
                                                  firstLabel: firstLabel,
                                                  nodes: treeNodes))
        } else {
            content = AnyView(JournalCardView(article: article,
                                              excerpt: excerptInfo.text,
                                              excerptWordCount: excerptInfo.words,
                                              translation: translationText,
                                              dateText: JournalDateText.display(for: input.dateKey),
                                              firstLabel: firstLabel,
                                              words: collectedWords))
        }
        let card = content
            .environmentObject(app)
            .padding(14)
            .background(Theme.paper)
            .frame(width: 360)
            .fixedSize(horizontal: false, vertical: true)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}

// MARK: - 手帐集

struct JournalCollectionView: View {
    @EnvironmentObject private var app: AppState
    @State private var previewInput: JournalPreviewInput?
    @State private var refreshID = UUID()

    private var records: [JournalRecord] {
        _ = refreshID
        return app.store.journalRecords()
    }

    var body: some View {
        JournalScroll {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    JournalSectionTitle("我的手帐", detail: "\(records.count) 张",
                                        sectionID: "journal_collection")
                    Spacer()
                }

                if records.isEmpty {
                    JournalEmptyState(
                        title: "还没有小手帐",
                        message: "在今日页点「今日手帐」，把今天完成的第一段练习做成小卡存起来。")
                } else {
                    ForEach(records) { record in
                        Button {
                            previewInput = JournalPreviewInput(articleID: record.articleId,
                                                               dateKey: record.dateKey,
                                                               fromCollection: true)
                        } label: {
                            row(record)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                app.store.deleteJournalRecord(record.id)
                                refreshID = UUID()
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("手帐集")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $previewInput) { input in
            JournalPreviewSheet(input: input)
                .environmentObject(app)
        }
    }

    private func row(_ record: JournalRecord) -> some View {
        HandDrawnCard(style: record.id % 2 == 0 ? .sticky : .stickyMint,
                      seed: 9500 + record.id, fold: true) {
            HStack(alignment: .center, spacing: 12) {
                DecorSticker(name: "stickers/book_pencil", width: 30)
                VStack(alignment: .leading, spacing: 5) {
                    Text(app.offline.article(id: record.articleId)?.title ?? "这段练习已不在离线包")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                    Text("\(JournalDateText.display(for: record.dateKey)) · 摘录 \(record.excerptWords) 词")
                        .font(.caption)
                        .foregroundStyle(Theme.sub)
                }
                .layoutPriority(1)
                DecorSticker(
                    name: app.decor.pick(pool: DecorPools.headerFlowers,
                                         slot: "journal_row_\(record.id)",
                                         pageID: "journal_collection"),
                    width: 26
                )
            }
        }
    }
}
