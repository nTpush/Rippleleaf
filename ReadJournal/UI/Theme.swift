import SwiftUI

// MARK: - Product theme

/// 固定练段库的情感主线：译过的段落不会消失，读过的文字与生词会在重逢中留下回响。
enum JournalIdea {
    static let motto = "恋恋不忘，必有回响。"
    static let homeNote = "每天一小段，译过的文字与遇见的词，会在一次次重逢里，慢慢成为自己的东西。"
    static let readerNote = "把译过的段落留下，把遇见的词记住。下一次重逢，就是回响。"
    static let reviewNote = "每一次想起，都是一次回响。"
}

// MARK: - Design tokens

enum Theme {
    static let paper = Color(red: 0.980, green: 0.973, blue: 0.953)
    static let card = Color.white
    static let ink = Color(red: 0.141, green: 0.129, blue: 0.110)
    static let sub = Color(red: 0.400, green: 0.376, blue: 0.337)
    static let accent = Color(red: 0.725, green: 0.341, blue: 0.243)
    static let peach = Color(red: 0.910, green: 0.510, blue: 0.420)
    static let butter = Color(red: 0.953, green: 0.788, blue: 0.412)
    static let mint = Color(red: 0.239, green: 0.545, blue: 0.455)
    static let lav = Color(red: 0.459, green: 0.376, blue: 0.706)
    static let stroke = Color(red: 0.804, green: 0.725, blue: 0.639)
    static let soft = Color(red: 1.000, green: 0.953, blue: 0.902)
    static let mintBg = Color(red: 0.918, green: 0.969, blue: 0.945)
    static let lavBg = Color(red: 0.949, green: 0.933, blue: 0.984)
    static let line = Color(red: 0.906, green: 0.867, blue: 0.800)

    enum CardStyle {
        case white, cream, peach, mint, lav, sticky, stickyMint

        var fill: Color {
            switch self {
            case .white: return .white
            case .cream: return Color(red: 1.000, green: 0.984, blue: 0.941)
            case .peach: return Color(red: 1.000, green: 0.949, blue: 0.906)
            case .mint: return Color(red: 0.929, green: 0.973, blue: 0.953)
            case .lav: return Color(red: 0.953, green: 0.933, blue: 0.984)
            case .sticky: return Color(red: 1.000, green: 0.957, blue: 0.824)
            case .stickyMint: return Color(red: 0.918, green: 0.965, blue: 0.945)
            }
        }

        var stroke: Color {
            switch self {
            case .white, .cream: return Theme.stroke
            case .peach: return Color(red: 0.875, green: 0.675, blue: 0.584)
            case .mint, .stickyMint: return Color(red: 0.663, green: 0.820, blue: 0.757)
            case .lav: return Color(red: 0.769, green: 0.706, blue: 0.878)
            case .sticky: return Color(red: 0.867, green: 0.745, blue: 0.486)
            }
        }
    }
}

// MARK: - Safe journal background

/// 背景只绘制在系统分配的尺寸内，不再用图片固有尺寸撑大根布局。
struct JournalBackground: View {
    @EnvironmentObject private var app: AppState
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Theme.paper))
            guard app.decor.enabled else { return }
            let spacing: CGFloat = 28
            var y: CGFloat = 14
            while y < size.height {
                var x: CGFloat = 14
                while x < size.width {
                    let dot = Path(ellipseIn: CGRect(x: x, y: y, width: 1.5, height: 1.5))
                    context.fill(dot, with: .color(Theme.stroke.opacity(0.24)))
                    x += spacing
                }
                y += spacing
            }
            // 角落里几枚淡淡的手绘小图案，随日历日稳定变化，不参与布局尺寸
            let seed = StableHash.u64("bg|\(app.dayKey)")
            let tint = colorScheme == .dark ? Theme.stroke.opacity(0.22) : Theme.peach.opacity(0.20)
            for i in 0..<5 {
                let rx = CGFloat((seed >> (i * 5)) % 1000) / 1000
                let ry = CGFloat((seed >> (i * 7 + 3)) % 1000) / 1000
                let x = 18 + rx * max(1, size.width - 54)
                let y = 30 + ry * max(1, size.height - 80)
                let s: CGFloat = 7 + CGFloat(i % 3) * 3
                var heart = Path()
                heart.move(to: CGPoint(x: x, y: y + s * 0.35))
                heart.addCurve(to: CGPoint(x: x - s * 0.55, y: y - s * 0.1),
                               control1: CGPoint(x: x - s * 1.1, y: y - s * 0.2),
                               control2: CGPoint(x: x - s * 0.75, y: y - s * 0.85))
                heart.addCurve(to: CGPoint(x: x, y: y - s * 0.35),
                               control1: CGPoint(x: x - s * 0.25, y: y - s * 0.8),
                               control2: CGPoint(x: x, y: y - s * 0.6))
                heart.addCurve(to: CGPoint(x: x + s * 0.55, y: y - s * 0.1),
                               control1: CGPoint(x: x, y: y - s * 0.6),
                               control2: CGPoint(x: x + s * 0.75, y: y - s * 0.85))
                heart.addCurve(to: CGPoint(x: x, y: y + s * 0.35),
                               control1: CGPoint(x: x + s * 1.1, y: y - s * 0.2),
                               control2: CGPoint(x: x + s * 0.55, y: y - s * 0.2))
                context.fill(heart, with: .color(tint))
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct JournalScroll<Content: View>: View {
    @ViewBuilder let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
        }
        .background(JournalBackground())
        .scrollDismissesKeyboard(.interactively)
    }
}

// MARK: - Hand-drawn shapes

struct HandDrawnRect: InsettableShape {
    var seed: Int = 0
    var radius: CGFloat = 16
    var insetAmount: CGFloat = 0

    func inset(by amount: CGFloat) -> some InsettableShape {
        var copy = self
        copy.insetAmount += amount
        return copy
    }

    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: insetAmount + 0.8, dy: insetAmount + 0.8)
        guard r.width > 3, r.height > 3 else { return Path() }
        let rad = min(radius, min(r.width, r.height) / 3)
        var points: [CGPoint] = []

        func add(_ x: CGFloat, _ y: CGFloat, _ index: Int) {
            let hash = StableHash.u64("journal|\(seed)|\(index)")
            let dx = (CGFloat(hash % 200) / 100 - 1) * 0.75
            let dy = (CGFloat((hash >> 16) % 200) / 100 - 1) * 0.75
            points.append(CGPoint(x: x + dx, y: y + dy))
        }

        let steps = 8
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            add(r.minX + rad + t * (r.width - 2 * rad), r.minY, i)
        }
        for i in 1...4 {
            let angle = -CGFloat.pi / 2 + CGFloat(i) / 4 * CGFloat.pi / 2
            add(r.maxX - rad + cos(angle) * rad, r.minY + rad + sin(angle) * rad, 20 + i)
        }
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            add(r.maxX, r.minY + rad + t * (r.height - 2 * rad), 30 + i)
        }
        for i in 1...4 {
            let angle = CGFloat(i) / 4 * CGFloat.pi / 2
            add(r.maxX - rad + cos(angle) * rad, r.maxY - rad + sin(angle) * rad, 50 + i)
        }
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            add(r.maxX - rad - t * (r.width - 2 * rad), r.maxY, 60 + i)
        }
        for i in 1...4 {
            let angle = CGFloat.pi / 2 + CGFloat(i) / 4 * CGFloat.pi / 2
            add(r.minX + rad + cos(angle) * rad, r.maxY - rad + sin(angle) * rad, 80 + i)
        }
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            add(r.minX, r.maxY - rad - t * (r.height - 2 * rad), 90 + i)
        }
        for i in 1...3 {
            let angle = CGFloat.pi + CGFloat(i) / 4 * CGFloat.pi / 2
            add(r.minX + rad + cos(angle) * rad, r.minY + rad + sin(angle) * rad, 110 + i)
        }

        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        path.closeSubpath()
        return path
    }
}

struct FoldCorner: Shape {
    let size: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX - size, y: rect.maxY - 1))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.maxY - size))
        path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.maxY - 1))
        path.closeSubpath()
        return path
    }
}

struct HandDrawnCard<Content: View>: View {
    let style: Theme.CardStyle
    let seed: Int
    let fold: Bool
    let padding: EdgeInsets
    @ViewBuilder let content: Content

    init(style: Theme.CardStyle = .white, seed: Int = 1, fold: Bool = false,
         tilt: CGFloat = 0,
         padding: EdgeInsets = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
         @ViewBuilder content: () -> Content) {
        self.style = style
        self.seed = seed
        self.fold = fold
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding)
            .background {
                HandDrawnRect(seed: seed, radius: fold ? 7 : 16)
                    .fill(style.fill)
                    .shadow(color: style.stroke.opacity(0.22), radius: 0, x: 1.5, y: 2)
            }
            .overlay {
                HandDrawnRect(seed: seed, radius: fold ? 7 : 16)
                    .stroke(style.stroke, lineWidth: 1.25)
                    .allowsHitTesting(false)
            }
            .overlay(alignment: .bottomTrailing) {
                if fold {
                    FoldCorner(size: 18)
                        .fill(Color(red: 0.941, green: 0.867, blue: 0.686))
                        .overlay(FoldCorner(size: 18).stroke(style.stroke, lineWidth: 0.7))
                        .allowsHitTesting(false)
                }
            }
    }
}

// MARK: - Controls

struct PrimaryButton: View {
    enum Style { case solid, soft, ghost }

    let title: String
    var systemImage: String?
    var sticker: String?
    var style: Style = .solid
    var action: () -> Void = {}

    init(_ title: String, systemImage: String? = nil, sticker: String? = nil,
         style: Style = .solid, action: @escaping () -> Void = {}) {
        self.title = title
        self.systemImage = systemImage
        self.sticker = sticker
        self.style = style
        self.action = action
    }

    private var foreground: Color {
        switch style {
        case .solid: return .white
        case .soft: return Theme.accent
        case .ghost: return Theme.sub
        }
    }

    private var background: Color {
        switch style {
        case .solid: return Theme.accent
        case .soft: return Theme.soft
        case .ghost: return Color.white.opacity(0.7)
        }
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if let sticker {
                    DecorSticker(name: sticker, width: 22)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(foreground)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 12)
            .background(background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(style == .solid ? Theme.accent : Theme.stroke.opacity(0.85), lineWidth: 1)
            }
        }
        .buttonStyle(.plain)
        .contentShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct TagChip: View {
    enum Tone { case mint, peach, lav, butter }
    let text: String
    var tone: Tone = .mint

    init(_ text: String, tone: Tone = .mint) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tone == .mint ? Theme.mint
                             : (tone == .peach ? Theme.accent
                                : (tone == .lav ? Theme.lav
                                   : Color(red: 0.63, green: 0.45, blue: 0.15))))
            .lineLimit(2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(tone == .mint ? Theme.mintBg
                        : (tone == .peach ? Theme.soft
                           : (tone == .lav ? Theme.lavBg : Theme.soft)),
                        in: Capsule())
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct FilterChip: View {
    let text: String
    let on: Bool
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.caption.weight(on ? .semibold : .regular))
                .foregroundStyle(on ? Color.white : Theme.sub)
                .lineLimit(1)
                .frame(minHeight: 36)
                .padding(.horizontal, 13)
                .background(on ? Theme.accent : Color.white.opacity(0.8), in: Capsule())
                .overlay(Capsule().stroke(on ? Theme.accent : Theme.stroke, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(minHeight: 44)
    }
}

struct JournalIconButton: View {
    let systemName: String
    let label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.accent)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct JournalSectionTitle: View {
    @EnvironmentObject private var app: AppState
    let title: String
    var detail: String?
    var sectionID: String?

    init(_ title: String, detail: String? = nil, sectionID: String? = nil) {
        self.title = title
        self.detail = detail
        self.sectionID = sectionID
    }

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title).font(.headline).foregroundStyle(Theme.ink)
            if let detail {
                Text(detail).font(.caption).foregroundStyle(Theme.sub)
            }
            Spacer(minLength: 0)
            if let sectionID,
               let flower = app.decor.pick(pool: DecorPools.headerFlowers,
                                           slot: "header_flower", pageID: sectionID) {
                DecorSticker(name: flower, width: 22, rotation: -8)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct JournalStat: View {
    let value: String
    let label: String
    var color: Color = Theme.ink

    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.title3.weight(.bold))
                .foregroundStyle(color)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.sub)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
        .accessibilityElement(children: .combine)
    }
}

struct JournalEmptyState: View {
    @EnvironmentObject private var app: AppState
    let title: String
    let message: String
    var face: String? = nil
    var pageID: String = "empty"

    private var resolvedFace: String? {
        if let face { return face }
        return app.decor.pick(pool: DecorPools.emptyFaces, slot: "empty_face", pageID: pageID)
    }

    var body: some View {
        HandDrawnCard(style: .mint) {
            VStack(spacing: 10) {
                DecorSticker(name: resolvedFace, width: 48)
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Theme.sub)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
        }
    }
}

struct WobblyDivider: View {
    var body: some View {
        Rectangle()
            .fill(Theme.line)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}
