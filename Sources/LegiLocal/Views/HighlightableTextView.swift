import SwiftUI
import AppKit

private extension NSAttributedString.Key {
    static let legiArticleRef = NSAttributedString.Key("LegiLocalArticleRef")
    static let legiArticleRefCodeId = NSAttributedString.Key("LegiLocalArticleRefCodeId")
}

final class HighlightableNSTextView: NSTextView {
    var activeTool: HighlighterTool = .none
    var currentHighlights: [TextHighlight] = []
    var onApplyColor: ((NSRange, HighlightColor) -> Void)?
    var onEraseRange: ((NSRange) -> Void)?
    var onEraseAtIndex: ((Int) -> Void)?
    var onOpenArticleRef: ((String, String?, Bool) -> Void)?

    private var contextClickCharIndex: Int?

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        if newSize.width > 0, let tc = textContainer {
            let target = NSSize(width: newSize.width, height: .greatestFiniteMagnitude)
            if abs(tc.containerSize.width - target.width) > 0.5 {
                tc.containerSize = target
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        super.mouseUp(with: event)
        let sel = selectedRange()

        switch activeTool {
        case .none:
            if sel.length == 0, let storage = textStorage, storage.length > 0 {
                let pt = convert(event.locationInWindow, from: nil)
                let idx = characterIndexForInsertion(at: pt)
                if idx < storage.length,
                   let refNum = storage.attribute(.legiArticleRef, at: idx, effectiveRange: nil) as? String {
                    let targetCodeId = storage.attribute(.legiArticleRefCodeId, at: idx, effectiveRange: nil) as? String
                    let isCmd = event.modifierFlags.contains(.command)
                    onOpenArticleRef?(refNum, targetCodeId, isCmd)
                }
            }
        case .color(let c):
            if sel.length > 0 {
                onApplyColor?(sel, c)
                setSelectedRange(NSRange(location: sel.location + sel.length, length: 0))
            }
        case .eraser:
            if sel.length > 0 {
                onEraseRange?(sel)
                setSelectedRange(NSRange(location: sel.location, length: 0))
            } else {
                let pt = convert(event.locationInWindow, from: nil)
                let idx = characterIndexForInsertion(at: pt)
                onEraseAtIndex?(idx)
            }
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let baseMenu = super.menu(for: event) ?? NSMenu()
        let sel = selectedRange()
        let pt = convert(event.locationInWindow, from: nil)
        let idx = characterIndexForInsertion(at: pt)
        contextClickCharIndex = idx

        if sel.length > 0 {
            var insertAt = 0
            for color in HighlightColor.allCases {
                let item = NSMenuItem(
                    title: "Surligner en \(color.label.lowercased())",
                    action: #selector(handleContextHighlight(_:)),
                    keyEquivalent: ""
                )
                item.target = self
                item.representedObject = color.rawValue
                baseMenu.insertItem(item, at: insertAt)
                insertAt += 1
            }

            let eraseItem = NSMenuItem(
                title: "Retirer le surlignage",
                action: #selector(handleContextEraseSelection),
                keyEquivalent: ""
            )
            eraseItem.target = self
            baseMenu.insertItem(eraseItem, at: insertAt)
            insertAt += 1

            baseMenu.insertItem(.separator(), at: insertAt)
        } else if currentHighlights.contains(where: { idx >= $0.location && idx < $0.end }) {
            let eraseOne = NSMenuItem(
                title: "Retirer ce surlignage",
                action: #selector(handleContextErasePoint),
                keyEquivalent: ""
            )
            eraseOne.target = self
            baseMenu.insertItem(eraseOne, at: 0)
            baseMenu.insertItem(.separator(), at: 1)
        }

        return baseMenu
    }

    @objc private func handleContextHighlight(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let color = HighlightColor(rawValue: raw) else { return }
        let sel = selectedRange()
        if sel.length > 0 {
            onApplyColor?(sel, color)
            setSelectedRange(NSRange(location: sel.location + sel.length, length: 0))
        }
    }

    @objc private func handleContextEraseSelection() {
        let sel = selectedRange()
        if sel.length > 0 {
            onEraseRange?(sel)
            setSelectedRange(NSRange(location: sel.location, length: 0))
        }
    }

    @objc private func handleContextErasePoint() {
        if let idx = contextClickCharIndex {
            onEraseAtIndex?(idx)
        }
    }
}

struct HighlightableTextView: NSViewRepresentable {
    let text: String
    let highlights: [TextHighlight]
    let activeTool: HighlighterTool
    let colorScheme: ColorScheme
    var fontSize: CGFloat = 16
    var fontStyle: ReadingFontStyle = .sans
    let onApplyColor: (NSRange, HighlightColor) -> Void
    let onEraseRange: (NSRange) -> Void
    let onEraseAtIndex: (Int) -> Void
    let onSelectionChanged: (NSRange) -> Void
    var onOpenArticleRef: ((String, String?, Bool) -> Void)? = nil

    private static let articleRefRegex = try? NSRegularExpression(
        pattern: #"\barticles?\s+([LRDA]\.?\s*\d[\d\-]*(?:\s+(?:bis|ter|quater|quinquies|sexies|septies|octies))?|\d[\d\-]*(?:\s+(?:bis|ter|quater|quinquies|sexies|septies|octies))?)(?:\s+du\s+(code\s+(?:civil|p[eé]nal|de\s+proc[eé]dure\s+civile|de\s+proc[eé]dure\s+p[eé]nale|de\s+commerce|du\s+travail|de\s+la\s+consommation|de\s+justice\s+administrative)))?"#,
        options: [.caseInsensitive]
    )

    final class Coordinator: NSObject, NSTextViewDelegate {
        var lastText: String = ""
        var lastHighlights: [TextHighlight] = []
        var lastDark: Bool?
        var lastFontSize: CGFloat = 16
        var lastFontStyle: ReadingFontStyle = .sans
        var onSelectionChanged: (NSRange) -> Void

        // Moteur de mesure isolé (ne perturbe jamais le textContainer affiché)
        private let measureStorage = NSTextStorage()
        private let measureLayoutManager = NSLayoutManager()
        private let measureContainer = NSTextContainer(size: NSSize(width: 700, height: CGFloat.greatestFiniteMagnitude))

        init(onSelectionChanged: @escaping (NSRange) -> Void) {
            self.onSelectionChanged = onSelectionChanged
            super.init()
            measureContainer.lineFragmentPadding = 0
            measureLayoutManager.addTextContainer(measureContainer)
            measureStorage.addLayoutManager(measureLayoutManager)
        }

        func setMeasuredString(_ attrStr: NSAttributedString) {
            measureStorage.setAttributedString(attrStr)
        }

        func measureHeight(forWidth width: CGFloat) -> CGFloat {
            measureContainer.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
            measureLayoutManager.ensureLayout(for: measureContainer)
            let used = measureLayoutManager.usedRect(for: measureContainer)
            let extra = measureLayoutManager.extraLineFragmentRect
            let rawHeight = max(used.maxY, extra.maxY)
            return max(26, ceil(rawHeight) + 2)
        }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let sel = tv.selectedRange()
            DispatchQueue.main.async {
                self.onSelectionChanged(sel)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelectionChanged: onSelectionChanged)
    }

    func makeNSView(context: Context) -> HighlightableNSTextView {
        let tv = HighlightableNSTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.backgroundColor = .clear
        tv.isRichText = true
        tv.isVerticallyResizable = false
        tv.isHorizontallyResizable = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.textContainer?.heightTracksTextView = false
        tv.delegate = context.coordinator
        _ = tv.layoutManager
        return tv
    }

    func updateNSView(_ tv: HighlightableNSTextView, context: Context) {
        let isDark = (colorScheme == .dark)
        tv.activeTool = activeTool
        tv.currentHighlights = highlights
        tv.onApplyColor = onApplyColor
        tv.onEraseRange = onEraseRange
        tv.onEraseAtIndex = onEraseAtIndex
        tv.onOpenArticleRef = onOpenArticleRef
        context.coordinator.onSelectionChanged = onSelectionChanged

        let needsRebuild =
            context.coordinator.lastText != text ||
            context.coordinator.lastHighlights != highlights ||
            context.coordinator.lastDark != isDark ||
            context.coordinator.lastFontSize != fontSize ||
            context.coordinator.lastFontStyle != fontStyle

        if needsRebuild {
            let prevSel = tv.selectedRange()
            let attrStr = buildAttributedString(isDark: isDark)
            tv.textStorage?.setAttributedString(attrStr)
            context.coordinator.setMeasuredString(attrStr)
            let maxLen = (text as NSString).length
            if prevSel.location + prevSel.length <= maxLen && context.coordinator.lastText == text {
                tv.setSelectedRange(prevSel)
            }
            context.coordinator.lastText = text
            context.coordinator.lastHighlights = highlights
            context.coordinator.lastDark = isDark
            context.coordinator.lastFontSize = fontSize
            context.coordinator.lastFontStyle = fontStyle
            tv.invalidateIntrinsicContentSize()
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: HighlightableNSTextView, context: Context) -> CGSize? {
        let isDark = (colorScheme == .dark)
        if context.coordinator.lastText != text ||
            context.coordinator.lastDark != isDark ||
            context.coordinator.lastFontSize != fontSize ||
            context.coordinator.lastFontStyle != fontStyle {
            let attrStr = buildAttributedString(isDark: isDark)
            context.coordinator.setMeasuredString(attrStr)
        }

        let width: CGFloat
        if let pw = proposal.width, pw.isFinite, pw > 0 {
            width = max(200, pw)
        } else if nsView.bounds.width > 0 {
            width = nsView.bounds.width
        } else {
            width = 700
        }

        let height = context.coordinator.measureHeight(forWidth: width)
        return CGSize(width: width, height: height)
    }

    private func buildAttributedString(isDark: Bool) -> NSAttributedString {
        let pStyle = NSMutableParagraphStyle()
        pStyle.lineSpacing = fontSize * 0.42
        pStyle.paragraphSpacing = 12

        let fgColor = isDark
            ? NSColor(calibratedWhite: 0.94, alpha: 1.0)
            : NSColor(calibratedRed: 0.08, green: 0.10, blue: 0.14, alpha: 1.0)

        let font: NSFont = (fontStyle == .serif)
            ? (NSFont(name: "Georgia", size: fontSize) ?? NSFont.systemFont(ofSize: fontSize))
            : NSFont.systemFont(ofSize: fontSize, weight: .regular)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: fgColor,
            .paragraphStyle: pStyle
        ]

        let attrStr = NSMutableAttributedString(string: text, attributes: attrs)
        let totalLen = attrStr.length

        // Renvois internes & inter-codes cliquables (ex. "article 1128", "article 1240 du code civil")
        if onOpenArticleRef != nil, let regex = Self.articleRefRegex {
            let nsText = text as NSString
            let linkColor = isDark
                ? NSColor(calibratedRed: 0.56, green: 0.58, blue: 0.98, alpha: 1.0)
                : NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.569, alpha: 1.0)
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: totalLen))
            for m in matches {
                let refNum = nsText.substring(with: m.range(at: 1))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                var targetCodeId: String? = nil
                var codeLabel = ""
                if m.numberOfRanges > 2 && m.range(at: 2).location != NSNotFound {
                    let phrase = nsText.substring(with: m.range(at: 2))
                    if let cid = ArticleFiliation.detectCodeId(fromPhrase: phrase) {
                        targetCodeId = cid
                        codeLabel = " (\(ArticleFiliation.codeCourt(for: cid)))"
                    }
                }
                var attrs: [NSAttributedString.Key: Any] = [
                    .legiArticleRef: refNum,
                    .foregroundColor: linkColor,
                    .underlineStyle: NSUnderlineStyle.single.rawValue,
                    .underlineColor: linkColor.withAlphaComponent(0.35),
                    .cursor: NSCursor.pointingHand,
                    .toolTip: "Cliquer pour ouvrir l'article \(refNum)\(codeLabel) (⌘-clic : nouvel onglet)"
                ]
                if let cid = targetCodeId {
                    attrs[.legiArticleRefCodeId] = cid
                }
                attrStr.addAttributes(attrs, range: m.range)
            }
        }

        for hl in highlights {
            let start = max(0, min(hl.location, totalLen))
            let end = max(start, min(hl.end, totalLen))
            let len = end - start
            if len > 0 {
                attrStr.addAttribute(
                    .backgroundColor,
                    value: LegiTheme.highlightNSColor(hl.color, dark: isDark),
                    range: NSRange(location: start, length: len)
                )
            }
        }
        return attrStr
    }
}
