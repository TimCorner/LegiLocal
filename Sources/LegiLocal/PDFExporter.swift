import AppKit
import Foundation

enum PDFExporter {
    private static let bleuFrance = NSColor(calibratedRed: 0.0, green: 0.0, blue: 0.569, alpha: 1.0)
    private static let textDark = NSColor(calibratedRed: 0.10, green: 0.12, blue: 0.16, alpha: 1.0)
    private static let textMuted = NSColor(calibratedRed: 0.38, green: 0.41, blue: 0.46, alpha: 1.0)

    static func exportArticlePDF(
        detail: ArticleDetail,
        note: ArticleNote?,
        highlights: [TextHighlight],
        to url: URL
    ) throws {
        let doc = NSMutableAttributedString()

        appendHeading(doc, "\(detail.code.titre) — Article \(detail.article.num)")
        appendSubtitle(doc, LegiFormatters.formatValidity(etat: detail.article.etat, debut: detail.article.dateDebut, fin: detail.article.dateFin) + "  ·  \(detail.article.id)")

        if !detail.breadcrumb.isEmpty {
            let path = detail.breadcrumb.map(\.titre).joined(separator: " / ")
            appendMeta(doc, path)
        }

        appendRule(doc)
        appendSectionLabel(doc, "DISPOSITION LÉGISLATIVE")

        let lawText = detail.article.textePlain
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n\n")

        let pStyle = NSMutableParagraphStyle()
        pStyle.lineSpacing = 4.5
        pStyle.paragraphSpacing = 8
        let lawAttr = NSMutableAttributedString(string: lawText + "\n\n", attributes: [
            .font: NSFont(name: "Georgia", size: 11.5) ?? NSFont.systemFont(ofSize: 11.5),
            .foregroundColor: textDark,
            .paragraphStyle: pStyle
        ])
        let totalLen = (lawText as NSString).length
        for hl in highlights {
            let start = max(0, min(hl.location, totalLen))
            let end = max(start, min(hl.end, totalLen))
            if end > start {
                lawAttr.addAttribute(
                    .backgroundColor,
                    value: LegiTheme.highlightNSColor(hl.color, dark: false),
                    range: NSRange(location: start, length: end - start)
                )
            }
        }
        doc.append(lawAttr)

        let nota = LegiFormatters.stripHtml(detail.article.notaHtml)
        if !nota.isEmpty {
            appendSectionLabel(doc, "NOTA OFFICIEL")
            appendBody(doc, nota, size: 9.5, color: textMuted)
        }

        if let note = note {
            appendNoteContent(doc, note: note)
        }

        try writeAttributedStringToPDF(doc, to: url)
    }

    static func exportCollectionPDF(title: String, notes: [ArticleNote], to url: URL) throws {
        let doc = NSMutableAttributedString()
        appendHeading(doc, title)
        appendSubtitle(doc, "Fiche de révision LégiLocal · \(notes.count) article(s) · Exporté le \(LegiFormatters.formatDateFr(LegiFormatters.isoString(from: Date())))")
        appendRule(doc)

        let sorted = notes.sorted { ($0.codeTitre, $0.num) < ($1.codeTitre, $1.num) }
        for n in sorted {
            let subHead = NSMutableParagraphStyle()
            subHead.paragraphSpacingBefore = 12
            subHead.paragraphSpacing = 4
            doc.append(NSAttributedString(string: "\(n.codeTitre) — Article \(n.num)\n", attributes: [
                .font: NSFont.boldSystemFont(ofSize: 13.5),
                .foregroundColor: bleuFrance,
                .paragraphStyle: subHead
            ]))
            appendNoteContent(doc, note: n)
            appendRule(doc)
        }

        try writeAttributedStringToPDF(doc, to: url)
    }

    private static func appendNoteContent(_ doc: NSMutableAttributedString, note: ArticleNote) {
        if !note.tags.isEmpty {
            appendMeta(doc, "Collections : " + note.tags.joined(separator: " · "))
        }
        if !note.paperRef.trimmingCharacters(in: .whitespaces).isEmpty {
            appendMeta(doc, "Code papier : \(note.paperRef)")
        }
        if !note.jurisprudences.isEmpty {
            appendSectionLabel(doc, "JURISPRUDENCES ASSOCIÉES")
            for jp in note.jurisprudences {
                let pStyle = NSMutableParagraphStyle()
                pStyle.headIndent = 10
                pStyle.paragraphSpacing = 5
                doc.append(NSAttributedString(string: "• \(jp.ref)", attributes: [
                    .font: NSFont.boldSystemFont(ofSize: 10.5),
                    .foregroundColor: textDark,
                    .paragraphStyle: pStyle
                ]))
                let sum = jp.summary.trimmingCharacters(in: .whitespacesAndNewlines)
                if !sum.isEmpty {
                    doc.append(NSAttributedString(string: " — \(sum)", attributes: [
                        .font: NSFont.systemFont(ofSize: 10),
                        .foregroundColor: textMuted,
                        .paragraphStyle: pStyle
                    ]))
                }
                doc.append(NSAttributedString(string: "\n"))
            }
            doc.append(NSAttributedString(string: "\n"))
        }
        let body = note.content.trimmingCharacters(in: .whitespacesAndNewlines)
        if !body.isEmpty {
            appendSectionLabel(doc, "NOTES PERSONNELLES")
            appendBody(doc, body, size: 10.5, color: textDark)
        }
    }

    private static func appendHeading(_ doc: NSMutableAttributedString, _ text: String) {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacing = 4
        doc.append(NSAttributedString(string: text + "\n", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 19),
            .foregroundColor: bleuFrance,
            .paragraphStyle: p
        ]))
    }

    private static func appendSubtitle(_ doc: NSMutableAttributedString, _ text: String) {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacing = 4
        doc.append(NSAttributedString(string: text + "\n", attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: textMuted,
            .paragraphStyle: p
        ]))
    }

    private static func appendMeta(_ doc: NSMutableAttributedString, _ text: String) {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacing = 5
        doc.append(NSAttributedString(string: text + "\n", attributes: [
            .font: NSFont.systemFont(ofSize: 9.5),
            .foregroundColor: textMuted,
            .paragraphStyle: p
        ]))
    }

    private static func appendSectionLabel(_ doc: NSMutableAttributedString, _ text: String) {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacingBefore = 8
        p.paragraphSpacing = 4
        doc.append(NSAttributedString(string: text + "\n", attributes: [
            .font: NSFont.boldSystemFont(ofSize: 9),
            .foregroundColor: bleuFrance,
            .kern: 0.6,
            .paragraphStyle: p
        ]))
    }

    private static func appendBody(_ doc: NSMutableAttributedString, _ text: String, size: CGFloat, color: NSColor) {
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 3.5
        p.paragraphSpacing = 8
        doc.append(NSAttributedString(string: text + "\n\n", attributes: [
            .font: NSFont.systemFont(ofSize: size),
            .foregroundColor: color,
            .paragraphStyle: p
        ]))
    }

    private static func appendRule(_ doc: NSMutableAttributedString) {
        let p = NSMutableParagraphStyle()
        p.paragraphSpacing = 8
        doc.append(NSAttributedString(string: "────────────────────────────────────────────────────────────\n", attributes: [
            .font: NSFont.systemFont(ofSize: 8),
            .foregroundColor: NSColor(calibratedWhite: 0.82, alpha: 1.0),
            .paragraphStyle: p
        ]))
    }

    private static func writeAttributedStringToPDF(_ doc: NSAttributedString, to url: URL) throws {
        // Rendu PDF A4 natif paginé via CoreGraphics + NSLayoutManager (sans boîte de dialogue d'impression)
        let pageWidth: CGFloat = 595.28   // A4 pt
        let pageHeight: CGFloat = 841.89
        let marginX: CGFloat = 48
        let marginY: CGFloat = 48
        let contentWidth = pageWidth - marginX * 2
        let contentHeight = pageHeight - marginY * 2

        let storage = NSTextStorage(attributedString: doc)
        let layoutManager = NSLayoutManager()
        storage.addLayoutManager(layoutManager)

        var containers: [NSTextContainer] = []
        var lastRenderedGlyph = 0
        let totalGlyphs = layoutManager.numberOfGlyphs

        while lastRenderedGlyph < totalGlyphs || containers.isEmpty {
            let tc = NSTextContainer(size: NSSize(width: contentWidth, height: contentHeight))
            tc.lineFragmentPadding = 0
            layoutManager.addTextContainer(tc)
            containers.append(tc)

            let glyphRange = layoutManager.glyphRange(for: tc)
            if glyphRange.length == 0 { break }
            lastRenderedGlyph = NSMaxRange(glyphRange)
        }

        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            throw NSError(domain: "LegiLocal.PDF", code: 1, userInfo: [NSLocalizedDescriptionKey: "Impossible de créer le contexte PDF."])
        }

        for (idx, tc) in containers.enumerated() {
            ctx.beginPDFPage(nil)

            // Filet Bleu France vertical discret en marge gauche
            ctx.setFillColor(bleuFrance.cgColor)
            ctx.fill(CGRect(x: 24, y: marginY, width: 2.5, height: contentHeight))

            // Dessin du texte retourné dans les coordonnées AppKit (origine en haut à gauche)
            ctx.saveGState()
            ctx.translateBy(x: 0, y: pageHeight)
            ctx.scaleBy(x: 1, y: -1)
            NSGraphicsContext.saveGraphicsState()
            let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
            NSGraphicsContext.current = nsCtx
            let glyphRange = layoutManager.glyphRange(for: tc)
            let origin = NSPoint(x: marginX, y: marginY)
            layoutManager.drawBackground(forGlyphRange: glyphRange, at: origin)
            layoutManager.drawGlyphs(forGlyphRange: glyphRange, at: origin)
            NSGraphicsContext.restoreGraphicsState()
            ctx.restoreGState()

            // Pied de page
            let footer = "LégiLocal · Page \(idx + 1) / \(containers.count)" as NSString
            ctx.saveGState()
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
            footer.draw(
                at: NSPoint(x: marginX, y: 20),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 8.5),
                    .foregroundColor: NSColor(calibratedWhite: 0.55, alpha: 1.0)
                ]
            )
            NSGraphicsContext.restoreGraphicsState()
            ctx.restoreGState()

            ctx.endPDFPage()
        }

        ctx.closePDF()
        try pdfData.write(to: url, options: .atomic)
    }
}
