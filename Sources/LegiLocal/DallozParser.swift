import Foundation

enum DallozParser {
    private static let htmlTagRegex = try? NSRegularExpression(pattern: "<[^>]+>", options: [])
    private static let multiSpaceRegex = try? NSRegularExpression(pattern: "[ \\t\\u{00A0}]+", options: [])
    private static let multiNewlineRegex = try? NSRegularExpression(pattern: "\\n{3,}", options: [])

    /// Détecte les citations de jurisprudence française fréquentes dans les Codes annotés Dalloz.
    private static let citationStartPattern =
        #"(?m)^\s*(?:[•\-\*▪▸\d]+[\.\)]\s*)?((?:Cass\.\s*)?(?:Ass\.\s*plén\.|Ch\.\s*mixte|Civ\.\s*(?:1re|2e|3e|1ère|2ème|3ème)|Req\.|Com\.|Soc\.|Crim\.|CE(?:\s*,\s*(?:ass\.|sect\.|CHR|sous-sect\.))?|Cons\.\s*const\.|CEDH|CJUE|CJCE|T\.\s*confl\.|TGI|TJ|TC|CA\s+[A-ZÉÈÊÀÂÇ][A-Za-zÉÈÊÀÂÇéèêàâç\- ]+|CAA\s+[A-ZÉÈÊÀÂÇ][A-Za-zÉÈÊÀÂÇéèêàâç\- ]+|TA\s+[A-ZÉÈÊÀÂÇ][A-Za-zÉÈÊÀÂÇéèêàâç\- ]+)[^\n]{0,140}?(?:\d{4}|\d{2}-\d{2}\.\d{3}|QPC|DC|n°\s*[\d\.\-\/]+))"#

    private static let citationStartRegex = try? NSRegularExpression(pattern: citationStartPattern, options: [])

    private static let articleHeaderPattern =
        #"(?im)^\s*(?:art(?:icle)?\.?\s*)([LRDA]\.?\s*\d[\d\-]*(?:\s+(?:bis|ter|quater|quinquies|sexies|septies|octies))?|\d[\d\-]*(?:\s+(?:bis|ter|quater|quinquies|sexies|septies|octies))?)(?:\s*[\-–—:]|\s*$)"#

    private static let articleHeaderRegex = try? NSRegularExpression(pattern: articleHeaderPattern, options: [])

    static func cleanRawText(_ raw: String) -> String {
        var s = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        // Si le contenu ressemble à du HTML (export Dalloz.fr sauvegardé), on convertit les sauts de bloc
        if s.contains("<p") || s.contains("<div") || s.contains("<br") || s.contains("<li") {
            s = s.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: "", options: [.regularExpression, .caseInsensitive])
            s = s.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: "", options: [.regularExpression, .caseInsensitive])
            s = s.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
            s = s.replacingOccurrences(of: "</(p|div|li|tr|h[1-6])\\s*>", with: "\n\n", options: [.regularExpression, .caseInsensitive])
            if let regex = htmlTagRegex {
                s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
            }
            s = decodeHtmlEntities(s)
        }

        if let regex = multiSpaceRegex {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: " ")
        }
        let lines = s.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        s = lines.joined(separator: "\n")
        if let regex = multiNewlineRegex {
            s = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "\n\n")
        }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func decodeHtmlEntities(_ input: String) -> String {
        let map: [String: String] = [
            "&nbsp;": " ", "&amp;": "&", "&lt;": "<", "&gt;": ">",
            "&quot;": "\"", "&#39;": "'", "&apos;": "'",
            "&laquo;": "«", "&raquo;": "»", "&rsquo;": "'", "&lsquo;": "'",
            "&ndash;": "–", "&mdash;": "—", "&hellip;": "…", "&deg;": "°"
        ]
        var s = input
        for (k, v) in map {
            s = s.replacingOccurrences(of: k, with: v)
        }
        return s
    }

    static func parseJurisprudences(from rawText: String) -> [JurisprudenceEntry] {
        let cleaned = cleanRawText(rawText)
        guard !cleaned.isEmpty else { return [] }

        var entries: [JurisprudenceEntry] = []
        var seen = Set<String>()

        func appendEntry(ref: String, summary: String) {
            let r = ref.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".:;-–—•")))
            let sum = summary.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":;-–—")))
            guard r.count >= 4 else { return }
            let key = "\(r.lowercased())|\(sum.prefix(60).lowercased())"
            guard !seen.contains(key) else { return }
            seen.insert(key)
            entries.append(JurisprudenceEntry(ref: String(r.prefix(240)), summary: sum))
        }

        let ns = cleaned as NSString
        let blocks = splitIntoAnnotationBlocks(cleaned)

        for block in blocks {
            let trimmed = block.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.count >= 6 else { continue }

            // Ignore les titres de section purement génériques Dalloz
            let lower = trimmed.lowercased()
            if lower == "jurisprudence" || lower == "annotations" || lower == "bibliographie" || lower == "références" {
                continue
            }

            if let match = firstCitationMatch(in: trimmed) {
                let mNs = trimmed as NSString
                let refStr = mNs.substring(with: match.range(at: 1))
                let afterStart = match.range.location + match.range.length
                let beforeStr = match.range.location > 0
                    ? mNs.substring(to: match.range.location).trimmingCharacters(in: .whitespacesAndNewlines)
                    : ""
                let afterStr = afterStart < mNs.length
                    ? mNs.substring(from: afterStart).trimmingCharacters(in: .whitespacesAndNewlines)
                    : ""

                var summaryParts: [String] = []
                if !beforeStr.isEmpty { summaryParts.append(beforeStr) }
                if !afterStr.isEmpty { summaryParts.append(afterStr) }
                appendEntry(ref: refStr, summary: summaryParts.joined(separator: " — "))
                continue
            }

            // Sinon, vérifier s'il y a un séparateur "—", " : ", ou première ligne = référence
            let lines = trimmed.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            if lines.count >= 2 {
                appendEntry(ref: lines[0], summary: lines.dropFirst().joined(separator: " "))
            } else if let sepRange = trimmed.range(of: " : ") ?? trimmed.range(of: " — ") ?? trimmed.range(of: " - ") {
                let left = String(trimmed[..<sepRange.lowerBound])
                let right = String(trimmed[sepRange.upperBound...])
                appendEntry(ref: left, summary: right)
            } else if let lastRef = splitInlineCitation(trimmed) {
                appendEntry(ref: lastRef.ref, summary: lastRef.summary)
            } else {
                appendEntry(ref: String(trimmed.prefix(120)), summary: trimmed.count > 120 ? trimmed : "")
            }
        }

        _ = ns
        return entries
    }

    private static func splitIntoAnnotationBlocks(_ text: String) -> [String] {
        // Si un paragraphe contient le séparateur caractéristique Dalloz `●`
        let rawParas = text.components(separatedBy: "\n\n")
        var result: [String] = []
        for para in rawParas {
            let p = para.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !p.isEmpty else { continue }
            if p.contains("●") {
                let parts = p.components(separatedBy: "●").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                if parts.count >= 2 {
                    // Le premier segment avant `●` est souvent le principe / résumé de la première décision
                    let lead = parts[0]
                    let rest = Array(parts.dropFirst())
                    if let _ = firstCitationMatch(in: lead) {
                        result.append(contentsOf: parts)
                    } else if let firstCite = rest.first {
                        result.append("\(lead)\n\(firstCite)")
                        result.append(contentsOf: rest.dropFirst())
                    } else {
                        result.append(contentsOf: parts)
                    }
                    continue
                }
            }
            // Si un paragraphe contient plusieurs puces ou plusieurs citations débutant une ligne, on redécoupe
            if let regex = citationStartRegex {
                let ns = p as NSString
                let matches = regex.matches(in: p, range: NSRange(location: 0, length: ns.length))
                if matches.count > 1 {
                    for (i, m) in matches.enumerated() {
                        let start = m.range.location
                        let end = (i + 1 < matches.count) ? matches[i + 1].range.location : ns.length
                        let slice = ns.substring(with: NSRange(location: start, length: end - start))
                        result.append(slice)
                    }
                    continue
                }
            }
            let bulletLines = p.components(separatedBy: "\n")
            if bulletLines.count > 1 && bulletLines.allSatisfy({ $0.hasPrefix("•") || $0.hasPrefix("- ") || $0.hasPrefix("▪") }) {
                result.append(contentsOf: bulletLines)
            } else {
                result.append(p)
            }
        }
        return result
    }

    private static func firstCitationMatch(in text: String) -> NSTextCheckingResult? {
        guard let regex = citationStartRegex else { return nil }
        let ns = text as NSString
        return regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length))
    }

    private static func splitInlineCitation(_ text: String) -> (ref: String, summary: String)? {
        let pattern = #"((?:Cass\.\s*)?(?:Ass\.\s*plén\.|Ch\.\s*mixte|Civ\.\s*(?:1re|2e|3e|1ère|2ème|3ème)|Req\.|Com\.|Soc\.|Crim\.|CE|Cons\.\s*const\.|CEDH|CJUE|T\.\s*confl\.)[^\n]{4,160}?(?:\d{4}|\d{2}-\d{2}\.\d{3}|QPC|DC)[^\n]{0,90})"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        let ref = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
        let before = ns.substring(to: match.range.location).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".:;-–—●")))
        let afterStart = match.range.location + match.range.length
        let after = afterStart < ns.length
            ? ns.substring(from: afterStart).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ".:;-–—")))
            : ""
        let summaryParts = [before, after].filter { !$0.isEmpty }
        return (ref, summaryParts.joined(separator: " — "))
    }

    /// Parse un copier-coller ou fichier contenant plusieurs articles annotés Dalloz (`Art. 1240`, `Article 1104`, etc.)
    static func parseBatchByArticle(from rawText: String) -> [(articleNum: String, entries: [JurisprudenceEntry])] {
        let cleaned = cleanRawText(rawText)
        guard !cleaned.isEmpty, let regex = articleHeaderRegex else { return [] }

        let ns = cleaned as NSString
        let matches = regex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return [] }

        var buckets: [(String, [JurisprudenceEntry])] = []
        for (i, m) in matches.enumerated() {
            let numRaw = ns.substring(with: m.range(at: 1))
                .replacingOccurrences(of: " ", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let bodyStart = m.range.location + m.range.length
            let bodyEnd = (i + 1 < matches.count) ? matches[i + 1].range.location : ns.length
            guard bodyEnd > bodyStart else { continue }
            let body = ns.substring(with: NSRange(location: bodyStart, length: bodyEnd - bodyStart))
            let entries = parseJurisprudences(from: body)
            if !entries.isEmpty {
                buckets.append((numRaw, entries))
            }
        }
        return buckets
    }
}

enum ExternalLegalLinks {
    private static let dallozCodeIds: [String: String] = [
        LegiCodeID.civil: "CCIV",
        LegiCodeID.penal: "CPEN",
        LegiCodeID.procCivile: "CPC",
        LegiCodeID.procPenale: "CPP",
        LegiCodeID.commerce: "CCOM",
        LegiCodeID.travail: "CTRA",
        LegiCodeID.consommation: "CCON",
        LegiCodeID.justiceAdmin: "CJA"
    ]

    static func dallozURL(codeId: String, baseURL: String = "https://www.dalloz.fr") -> URL? {
        let trimmedBase = baseURL
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let base = trimmedBase.isEmpty ? "https://www.dalloz.fr" : trimmedBase
        guard let docId = dallozCodeIds[codeId] else {
            return URL(string: "\(base)/documentation")
        }
        return URL(string: "\(base)/documentation/Document?id=\(docId)")
    }

    static func judilibreURL(codeTitre: String, num: String) -> URL? {
        let q = "article \(num) \(codeTitre)"
        guard let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return nil }
        return URL(string: "https://www.courdecassation.fr/recherche-judilibre?search_api_fulltext=\(enc)")
    }

    static func legifranceURL(articleId: String) -> URL? {
        guard articleId.hasPrefix("LEGIARTI") else { return nil }
        return URL(string: "https://www.legifrance.gouv.fr/codes/article_lc/\(articleId)")
    }
}
