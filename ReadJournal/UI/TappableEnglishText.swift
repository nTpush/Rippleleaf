import SwiftUI
import UIKit

/// 可点词英文段落。显式向 SwiftUI 提供尺寸，避免 UITextView 高度为零或横向溢出。
struct TappableEnglishText: UIViewRepresentable {
    let text: String
    let db: OfflineDB
    /// 生词本中的词（surface + lemma 小写集合）：只有命中的词才加下划线，文中不显示词形还原箭头。
    let collected: Set<String>
    let onTap: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(db: db, onTap: onTap)
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.isEditable = false
        textView.isSelectable = false
        textView.isScrollEnabled = false
        textView.backgroundColor = .clear
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.textContainer.widthTracksTextView = true
        textView.adjustsFontForContentSizeCategory = true
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.setContentHuggingPriority(.required, for: .vertical)
        textView.accessibilityLabel = text
        let tap = UITapGestureRecognizer(target: context.coordinator,
                                         action: #selector(Coordinator.handleTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delaysTouchesBegan = false
        textView.addGestureRecognizer(tap)
        context.coordinator.textView = textView
        updateUIView(textView, context: context)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.onTap = onTap
        context.coordinator.db = db
        textView.accessibilityLabel = text

        let bodyFont = UIFontMetrics(forTextStyle: .body)
            .scaledFont(for: .systemFont(ofSize: 17, weight: .medium))
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = 5
        paragraph.lineBreakMode = .byWordWrapping

        let attributed = NSMutableAttributedString()
        var ranges: [(NSRange, String)] = []
        for token in TextTokenizer.tokenize(text, db: db) {
            if token.isWord {
                // 正文里的每一个英文单词都可单独点按收藏，不依赖本地词库是否收录该词形。
                let range = NSRange(location: attributed.length,
                                    length: (token.text as NSString).length)
                let inVocab = collected.contains(token.normalized)
                    || collected.contains(token.lookup?.surface.lowercased() ?? "")
                    || collected.contains(token.lookup?.lemma.lowercased() ?? "")
                var attrs: [NSAttributedString.Key: Any] = [
                    .font: bodyFont,
                    .foregroundColor: UIColor(Theme.ink),
                    .paragraphStyle: paragraph
                ]
                if inVocab {
                    attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
                    attrs[.underlineColor] = UIColor(Theme.peach)
                    attrs[.backgroundColor] = UIColor(Theme.peach).withAlphaComponent(0.12)
                }
                attributed.append(NSAttributedString(string: token.text, attributes: attrs))
                ranges.append((range, token.lookup?.surface ?? token.normalized))
            } else {
                attributed.append(NSAttributedString(string: token.text, attributes: [
                    .font: bodyFont,
                    .foregroundColor: UIColor(Theme.ink),
                    .paragraphStyle: paragraph
                ]))
            }
        }
        textView.attributedText = attributed
        context.coordinator.ranges = ranges
        textView.invalidateIntrinsicContentSize()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView,
                      context: Context) -> CGSize? {
        let width = max(1, proposal.width ?? 320)
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fitting.height))
    }

    final class Coordinator: NSObject {
        var onTap: (String) -> Void
        var db: OfflineDB
        weak var textView: UITextView?
        var ranges: [(NSRange, String)] = []

        init(db: OfflineDB, onTap: @escaping (String) -> Void) {
            self.db = db
            self.onTap = onTap
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let textView else { return }
            let point = gesture.location(in: textView)
            let index = textView.layoutManager.characterIndex(
                for: point,
                in: textView.textContainer,
                fractionOfDistanceBetweenInsertionPoints: nil
            )
            guard index < (textView.text as NSString).length else { return }
            for (range, surface) in ranges where NSLocationInRange(index, range) {
                onTap(surface)
                return
            }
        }
    }
}
