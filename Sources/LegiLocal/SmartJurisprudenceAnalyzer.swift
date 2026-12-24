import Foundation

// MARK: - Smart Jurisprudence & Annotation Analysis Result

struct SmartJSAnalysisResult: Identifiable, Equatable {
    let id: UUID = UUID()
    let rawText: String
    var detectedCodeId: String
    var detectedCodeTitre: String
    var detectedArticleNum: String
    var jurisprudences: [JurisprudenceEntry]
    var extractedPourvois: [String]
    var hasAnnotations: Bool
    var generatedNoteText: String
    var suggestedTags: [String]
    var suggestedPaperRef: String
    var judilibreMatches: [JudilibreDecision] = []
    var usedGemini: Bool = false

    static func == (lhs: SmartJSAnalysisResult, rhs: SmartJSAnalysisResult) -> Bool {
        lhs.id == rhs.id &&
        lhs.detectedCodeId == rhs.detectedCodeId &&
        lhs.detectedArticleNum == rhs.detectedArticleNum &&
        lhs.jurisprudences == rhs.jurisprudences &&
        lhs.hasAnnotations == rhs.hasAnnotations &&
        lhs.generatedNoteText == rhs.generatedNoteText &&
        lhs.suggestedTags == rhs.suggestedTags &&
        lhs.judilibreMatches == rhs.judilibreMatches &&
        lhs.usedGemini == rhs.usedGemini
    }
}

// MARK: - Smart Jurisprudence Analyzer (Offline Heuristics + Optional Gemini)

enum SmartJurisprudenceAnalyzer {
    private static let jurisdictionRegex = try? NSRegularExpression(
        pattern: #"(?:\bCass\.\s*)?(?:\bAss\.\s*plén\.|\bCh\.\s*mixte|\bCiv\.\s*(?:1re|2e|3e|1ère|2ème|3ème)|\bReq\.|\bCom\.|\bSoc\.|\bCrim\.|\bCE\b|\bCons\.\s*const\.|\bCEDH\b|\bCJUE\b|\bCJCE\b|\bT\.\s*confl\.|\bCA\s+[A-ZÉÈÊÀÂÇ][A-Za-zÉÈÊÀÂÇéèêàâç\- ]+)"#,
        options: []
    )

    private static let pourvoiRegex = try? NSRegularExpression(
        pattern: #"\b(\d{2}-\d{2}\.\d{3})\b"#,
        options: []
    )

    private static let publicationRegex = try? NSRegularExpression(
        pattern: #"\b(?:Bull\.\s*(?:civ\.|crim\.)|RTD\s*civ\.|RTD\s*com\.|JCP\s*[GESE]?|Gaz\.\s*Pal\.|AJDA|D\.\s*(?:19|20)\d{2}|Rev\.\s*crit\.|Dalloz\s*(?:19|20)\d{2})\b"#,
        options: [.caseInsensitive]
    )

    private static let articleDetectRegex = try? NSRegularExpression(
        pattern: #"(?:art(?:icle)?\.?\s*)([LRDA]\.?\s*\d[\d\-]*(?:\s+(?:bis|ter|quater|quinquies|sexies|septies|octies))?|\d[\d\-]*(?:\s+(?:bis|ter|quater|quinquies|sexies|septies|octies))?)"#,
        options: [.caseInsensitive]
    )

    private static let numberedAnnotationRegex = try? NSRegularExpression(
        pattern: #"(?m)^\s*\d{1,3}[\.\)]\s+\S+"#,
        options: []
    )

    private static let annotationMarkerRegex = try? NSRegularExpression(
        pattern: #"(?:\bV\.\s*aussi\b|\bComp\.\s|\bObs\.\s|\bRappr\.\s|\bContra\b|\bSur\s+le\s+principe\b|\bEn\s+ce\s+sens\b|\bIl\s+résulte\s+de\b|\bLa\s+jurisprudence\b|\bNote\s*:)"#,
        options: [.caseInsensitive]
    )

    private static let paperRefRegex = try? NSRegularExpression(
        pattern: #"\b(Dalloz\s*(?:20\d{2})(?:\s*,\s*p\.\s*\d+)?)\b"#,
        options: [.caseInsensitive]
    )

    private static let themeKeywords: [(tag: String, keywords: [String])] = [
        ("Contrat", ["contrat", "contractuel", "renégociation", "synallagmatique", "consentement", "offre", "acceptation"]),
        ("Responsabilité", ["responsabilité", "préjudice", "dommage", "faute", "lien de causalité", "délictuel", "réparation"]),
        ("Bonne foi", ["bonne foi", "loyauté", "mauvaise foi"]),
        ("Imprévision", ["imprévision", "excessivement onéreuse", "renégociation"]),
        ("Nullité", ["nullité", "caducité", "résolution", "résiliation", "rescision"]),
        ("Preuve", ["preuve", "charge de la preuve", "présomption", "aveu", "écrit"]),
        ("Procédure", ["recevabilité", "forclusion", "prescription", "appel", "pourvoi", "compétence"]),
        ("Pénal", ["infraction", "délit", "crime", "peine", "légitime défense", "complice", "intention", "culpabilité"]),
        ("Sociétés", ["société", "dirigeant", "associé", "gérant", "abus de biens"]),
        ("Travail", ["salarié", "employeur", "licenciement", "contrat de travail", "heures supplémentaires"]),
        ("Famille", ["divorce", "filiation", "autorité parentale", "succession", "donation", "époux"]),
        ("Biens", ["propriété", "possession", "usufruit", "servitude", "prescription acquisitive"])
    ]

    /// Filtre strict pour la veille presse-papiers afin d'éviter les faux positifs sur du texte banal.
    static func looksLikeJurisprudenceOrAnnotation(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 25, trimmed.count <= 40_000 else { return false }

        // Ignore les URLs pures
        if !trimmed.contains(" ") && (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")) {
            return false
        }

        let ns = trimmed as NSString
        let range = NSRange(location: 0, length: ns.length)

        let hasJurisdiction = (jurisdictionRegex?.firstMatch(in: trimmed, range: range) != nil)
        let hasPourvoi = (pourvoiRegex?.firstMatch(in: trimmed, range: range) != nil)
        let hasPublication = (publicationRegex?.firstMatch(in: trimmed, range: range) != nil)
        let hasDallozBullet = trimmed.contains("●") && (hasJurisdiction || hasPourvoi || hasPublication)

        if hasPourvoi || hasDallozBullet { return true }
        if hasJurisdiction && (hasPublication || trimmed.count >= 45) { return true }
        if hasPublication && annotationMarkerRegex?.firstMatch(in: trimmed, range: range) != nil { return true }

        return false
    }

    static func analyze(
        rawText: String,
        activeArticle: ArticleDetail?,
        availableCodes: [CodeItem]
    ) -> SmartJSAnalysisResult {
        let cleaned = DallozParser.cleanRawText(rawText)
        let ns = cleaned as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // 1. Détection du code cible
        var detectedCodeId = activeArticle?.article.codeId ?? LegiCodeID.civil
        var detectedCodeTitre = activeArticle?.code.titre ?? "Code civil"
        let headerSlice = String(cleaned.prefix(240)).lowercased()

        let codePatterns: [(id: String, matches: [String])] = [
            (LegiCodeID.penal, ["code pénal", "c. pén.", "c. pen."]),
            (LegiCodeID.procCivile, ["procédure civile", "cpc", "c. pr. civ."]),
            (LegiCodeID.procPenale, ["procédure pénale", "cpp", "c. pr. pén."]),
            (LegiCodeID.commerce, ["code de commerce", "c. com."]),
            (LegiCodeID.travail, ["code du travail", "c. trav."]),
            (LegiCodeID.consommation, ["consommation", "c. consom."]),
            (LegiCodeID.justiceAdmin, ["justice administrative", "cja"]),
            (LegiCodeID.civil, ["code civil", "c. civ."])
        ]
        for entry in codePatterns {
            if entry.matches.contains(where: { headerSlice.contains($0) }) {
                if let known = availableCodes.first(where: { $0.id == entry.id }) {
                    detectedCodeId = known.id
                    detectedCodeTitre = known.titre
                } else if let opt = allDilaCodeOptions.first(where: { $0.id == entry.id }) {
                    detectedCodeId = opt.id
                    detectedCodeTitre = opt.titre
                }
                break
            }
        }

        // 2. Détection du numéro d'article
        var detectedArticleNum = activeArticle?.article.num ?? ""
        if let m = articleDetectRegex?.firstMatch(in: String(cleaned.prefix(160)), range: NSRange(location: 0, length: min(160, ns.length))) {
            let candidate = (String(cleaned.prefix(160)) as NSString).substring(with: m.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                detectedArticleNum = candidate
            }
        }

        // 3. Extraction des arrêts
        let jurisprudences = DallozParser.parseJurisprudences(from: cleaned)

        // 4. Extraction des numéros de pourvoi (pour vérification Judilibre)
        var pourvois: [String] = []
        var seenPourvois = Set<String>()
        if let pRegex = pourvoiRegex {
            for m in pRegex.matches(in: cleaned, range: fullRange) {
                let p = ns.substring(with: m.range(at: 1))
                if !seenPourvois.contains(p) {
                    seenPourvois.insert(p)
                    pourvois.append(p)
                }
            }
        }

        // 5. Détection des annotations / commentaires doctrinaux + génération de note structurée
        let hasNumbered = (numberedAnnotationRegex?.firstMatch(in: cleaned, range: fullRange) != nil)
        let hasMarkers = (annotationMarkerRegex?.firstMatch(in: cleaned, range: fullRange) != nil)
        let hasSubstantialSummary = jurisprudences.contains { $0.summary.trimmingCharacters(in: .whitespacesAndNewlines).count >= 45 }
        let hasAnnotations = hasNumbered || hasMarkers || hasSubstantialSummary

        var generatedNoteLines: [String] = []
        if hasAnnotations {
            let paras = cleaned
                .components(separatedBy: "\n\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }

            var annotationBullets: [String] = []
            for p in paras {
                let lower = p.lowercased()
                if lower == "jurisprudence" || lower == "annotations" || lower == "bibliographie" {
                    continue
                }
                // Si le paragraphe contient un principe/commentaire avant `●`
                if let bulletIdx = p.firstIndex(of: "●") {
                    let lead = String(p[..<bulletIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if lead.count >= 25 {
                        annotationBullets.append("• \(lead)")
                        continue
                    }
                }
                // Si le paragraphe est une annotation numérotée ou contient un marqueur doctrinal
                let pNs = p as NSString
                let pRange = NSRange(location: 0, length: pNs.length)
                if numberedAnnotationRegex?.firstMatch(in: p, range: pRange) != nil ||
                    annotationMarkerRegex?.firstMatch(in: p, range: pRange) != nil {
                    annotationBullets.append("• \(p.replacingOccurrences(of: "\n", with: " "))")
                }
            }

            if annotationBullets.isEmpty {
                // Fallback propre : utilise les résumés substantiels des arrêts extraits
                for jp in jurisprudences where jp.summary.count >= 45 {
                    annotationBullets.append("• \(jp.ref) : \(jp.summary)")
                }
            }

            if !annotationBullets.isEmpty {
                generatedNoteLines.append("Synthèse des annotations importées :")
                generatedNoteLines.append(contentsOf: annotationBullets)
            }
        }

        // 6. Référence code papier (ex. "Dalloz 2026, p. 1428")
        var paperRef = ""
        if let m = paperRefRegex?.firstMatch(in: cleaned, range: fullRange) {
            paperRef = ns.substring(with: m.range(at: 1))
        }

        // 7. Suggestions automatiques de tags thématiques
        let lowerAll = cleaned.lowercased()
        var tags: [String] = []
        if cleaned.contains("●") || lowerAll.contains("dalloz") || lowerAll.contains("rtd civ") || lowerAll.contains("d. 20") {
            tags.append("Dalloz")
        }
        if hasAnnotations {
            tags.append("Annotations")
        }
        for (tag, kws) in themeKeywords {
            if kws.contains(where: { lowerAll.contains($0) }) {
                tags.append(tag)
            }
            if tags.count >= 5 { break }
        }

        return SmartJSAnalysisResult(
            rawText: cleaned,
            detectedCodeId: detectedCodeId,
            detectedCodeTitre: detectedCodeTitre,
            detectedArticleNum: detectedArticleNum,
            jurisprudences: jurisprudences,
            extractedPourvois: pourvois,
            hasAnnotations: hasAnnotations,
            generatedNoteText: generatedNoteLines.joined(separator: "\n"),
            suggestedTags: tags,
            suggestedPaperRef: paperRef
        )
    }

    // MARK: - Optional Gemini AI Refinement (via URLSession, user-provided key)

    struct GeminiRefinementResult {
        let jurisprudences: [JurisprudenceEntry]
        let noteText: String
        let tags: [String]
    }

    static func refineWithGemini(
        rawText: String,
        articleLabel: String,
        apiKey: String
    ) async throws -> GeminiRefinementResult {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw NSError(domain: "LegiLocal.Gemini", code: 1, userInfo: [NSLocalizedDescriptionKey: "Clé API Gemini manquante."])
        }
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=\(key)") else {
            throw NSError(domain: "LegiLocal.Gemini", code: 2, userInfo: [NSLocalizedDescriptionKey: "URL Gemini invalide."])
        }

        let prompt = """
        Tu es un assistant juridique français expert. Analyse le texte brut ci-dessous (extrait de jurisprudence et/ou d'annotations pour \(articleLabel)).
        Réponds STRICTEMENT en JSON valide respectant exactement ce schéma :
        {
          "jurisprudences": [{"ref": "Civ. 1re, 12 mai 2021, n° 19-20.123", "summary": "Portée juridique concise en 1-2 phrases"}],
          "note": "Synthèse structurée claire des annotations et principes juridiques (texte brut avec puces •, chaîne vide s'il n'y a aucune annotation doctrinale)",
          "tags": ["Tag1", "Tag2"]
        }
        N'invente aucun arrêt ni aucun numéro de pourvoi absent du texte.

        TEXTE :
        \(rawText.prefix(12000))
        """

        let payload: [String: Any] = [
            "contents": [
                ["parts": [["text": prompt]]]
            ],
            "generationConfig": [
                "responseMimeType": "application/json",
                "temperature": 0.1
            ]
        ]

        var req = URLRequest(url: url, timeoutInterval: 25)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let errBody = String(data: data, encoding: .utf8) ?? ""
            throw NSError(domain: "LegiLocal.Gemini", code: 3, userInfo: [NSLocalizedDescriptionKey: "Erreur Gemini : \(errBody.prefix(180))"])
        }

        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = root["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let jsonText = parts.first?["text"] as? String,
              let innerData = jsonText.data(using: .utf8),
              let parsed = try JSONSerialization.jsonObject(with: innerData) as? [String: Any] else {
            throw NSError(domain: "LegiLocal.Gemini", code: 4, userInfo: [NSLocalizedDescriptionKey: "Réponse Gemini illisible."])
        }

        var entries: [JurisprudenceEntry] = []
        if let rawList = parsed["jurisprudences"] as? [[String: Any]] {
            for item in rawList {
                let ref = ((item["ref"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let sum = ((item["summary"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !ref.isEmpty {
                    entries.append(JurisprudenceEntry(ref: ref, summary: sum))
                }
            }
        }
        let noteText = ((parsed["note"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let tags = (parsed["tags"] as? [String])?.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? []
        return GeminiRefinementResult(jurisprudences: entries, noteText: noteText, tags: tags)
    }
}
