import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class DatabaseManager {
    private var db: OpaquePointer?
    private(set) var activeDbPath: String = ""
    private(set) var hasFts5: Bool = false

    deinit {
        close()
    }

    func close() {
        if let db = db {
            sqlite3_close(db)
            self.db = nil
            self.hasFts5 = false
        }
    }

    func open(path: String) -> Bool {
        close()
        guard FileManager.default.fileExists(atPath: path) else { return false }
        var handle: OpaquePointer?
        if sqlite3_open_v2(path, &handle, SQLITE_OPEN_READONLY, nil) == SQLITE_OK {
            self.db = handle
            self.activeDbPath = path
            self.hasFts5 = checkFts5Available()
            return true
        }
        if let handle = handle { sqlite3_close(handle) }
        return false
    }

    private func checkFts5Available() -> Bool {
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        let sql = "SELECT 1 FROM sqlite_master WHERE type = 'table' AND name = 'articles_fts' LIMIT 1"
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            return sqlite3_step(stmt) == SQLITE_ROW
        }
        return false
    }

    func getCodes() -> [CodeItem] {
        var items: [CodeItem] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT id, titre, titre_court, ordre FROM codes ORDER BY ordre ASC", -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                items.append(CodeItem(
                    id: colText(stmt, 0),
                    titre: colText(stmt, 1),
                    titreCourt: colText(stmt, 2),
                    ordre: colInt(stmt, 3)
                ))
            }
        }
        sqlite3_finalize(stmt)
        return items
    }

    // MARK: - Helpers

    private func colText(_ stmt: OpaquePointer?, _ idx: Int32) -> String {
        guard let cStr = sqlite3_column_text(stmt, idx) else { return "" }
        return String(cString: cStr)
    }

    private func colInt(_ stmt: OpaquePointer?, _ idx: Int32) -> Int {
        return Int(sqlite3_column_int64(stmt, idx))
    }

    private func bindText(_ stmt: OpaquePointer?, _ idx: Int32, _ value: String) {
        sqlite3_bind_text(stmt, idx, value, -1, SQLITE_TRANSIENT)
    }

    static func stripAccents(_ input: String) -> String {
        return input.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
    }

    static func normalizeNum(_ input: String) -> String {
        var s = stripAccents(input).lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if let regex = try? NSRegularExpression(pattern: "^art(?:icle)?\\.?\\s*", options: .caseInsensitive) {
            let range = NSRange(location: 0, length: s.utf16.count)
            s = regex.stringByReplacingMatches(in: s, options: [], range: range, withTemplate: "")
        }
        let parts = s.split(whereSeparator: { $0.isWhitespace })
        return parts.joined(separator: " ")
    }

    static func normalizeSearch(_ input: String) -> String {
        let folded = stripAccents(input).lowercased()
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-"))
        var result = ""
        var prevSpace = true
        for scalar in folded.unicodeScalars {
            if allowed.contains(scalar) {
                result.unicodeScalars.append(scalar)
                prevSpace = false
            } else if !prevSpace {
                result.append(" ")
                prevSpace = true
            }
        }
        return result.trimmingCharacters(in: .whitespaces)
    }

    // MARK: - Info

    func getDatabaseInfo() -> DatabaseInfo {
        var meta: [String: String] = [:]
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT key, value FROM metadata", -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                meta[colText(stmt, 0)] = colText(stmt, 1)
            }
        }
        sqlite3_finalize(stmt)

        var totalVersions = 0
        var uniqueArticles = 0
        if sqlite3_prepare_v2(db, "SELECT COUNT(*), COUNT(DISTINCT version_group) FROM articles", -1, &stmt, nil) == SQLITE_OK {
            if sqlite3_step(stmt) == SQLITE_ROW {
                totalVersions = colInt(stmt, 0)
                uniqueArticles = colInt(stmt, 1)
            }
        }
        sqlite3_finalize(stmt)

        var perCode: [CodeStats] = []
        let sql = """
        SELECT c.id, c.titre, c.titre_court,
               COUNT(a.id),
               SUM(CASE WHEN a.etat = 'VIGUEUR' THEN 1 ELSE 0 END)
        FROM codes c
        LEFT JOIN articles a ON a.code_id = c.id
        GROUP BY c.id
        ORDER BY c.ordre
        """
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                perCode.append(CodeStats(
                    id: colText(stmt, 0),
                    titre: colText(stmt, 1),
                    titreCourt: colText(stmt, 2),
                    totalVersions: colInt(stmt, 3),
                    vigueurCount: colInt(stmt, 4)
                ))
            }
        }
        sqlite3_finalize(stmt)

        return DatabaseInfo(
            dbPath: activeDbPath,
            source: meta["source"] ?? "demo",
            buildDate: meta["build_date"] ?? "Inconnue",
            totalVersions: totalVersions,
            uniqueArticles: uniqueArticles,
            perCode: perCode
        )
    }

    func getCode(id: String) -> CodeItem {
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, "SELECT id, titre, titre_court, ordre FROM codes WHERE id = ?", -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, id)
            if sqlite3_step(stmt) == SQLITE_ROW {
                let item = CodeItem(
                    id: colText(stmt, 0),
                    titre: colText(stmt, 1),
                    titreCourt: colText(stmt, 2),
                    ordre: colInt(stmt, 3)
                )
                sqlite3_finalize(stmt)
                return item
            }
        }
        sqlite3_finalize(stmt)
        let isPenal = id == LegiCodeID.penal
        return CodeItem(id: id, titre: isPenal ? "Code pénal" : "Code civil", titreCourt: isPenal ? "C. pén." : "C. civ.", ordre: isPenal ? 2 : 1)
    }

    // MARK: - Sections

    func getSections(codeId: String, parentId: String, date: String, showAbrogated: Bool) -> [SectionItem] {
        let sql = """
        SELECT s.id, s.code_id, s.parent_id, s.titre, COALESCE(s.etat, ''),
               COALESCE(s.date_debut, ''), COALESCE(s.date_fin, ''), COALESCE(s.ordre, 0),
               (SELECT COUNT(*) FROM sections s2 WHERE s2.parent_id = s.id),
               (SELECT COUNT(*) FROM articles a WHERE a.section_id = s.id)
        FROM sections s
        WHERE s.code_id = ? AND s.parent_id = ?
        ORDER BY s.ordre ASC, s.titre ASC
        """
        var rows: [SectionItem] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, codeId)
            bindText(stmt, 2, parentId)
            while sqlite3_step(stmt) == SQLITE_ROW {
                rows.append(SectionItem(
                    id: colText(stmt, 0),
                    codeId: colText(stmt, 1),
                    parentId: colText(stmt, 2),
                    titre: colText(stmt, 3),
                    etat: colText(stmt, 4),
                    dateDebut: colText(stmt, 5),
                    dateFin: colText(stmt, 6),
                    ordre: colInt(stmt, 7),
                    childSectionCount: colInt(stmt, 8),
                    articleCount: colInt(stmt, 9)
                ))
            }
        }
        sqlite3_finalize(stmt)

        if showAbrogated || date.isEmpty { return rows }
        return rows.filter { s in
            if !s.dateDebut.isEmpty && s.dateDebut > date { return false }
            if !s.dateFin.isEmpty && s.dateFin != "2999-01-01" && s.dateFin <= date { return false }
            if s.etat == "ABROGE" && s.dateFin.isEmpty { return false }
            return true
        }
    }

    private func getSectionById(_ sectionId: String) -> SectionItem? {
        let sql = """
        SELECT id, code_id, parent_id, titre, COALESCE(etat, ''), COALESCE(date_debut, ''), COALESCE(date_fin, ''), COALESCE(ordre, 0)
        FROM sections WHERE id = ?
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, sectionId)
            if sqlite3_step(stmt) == SQLITE_ROW {
                return SectionItem(
                    id: colText(stmt, 0),
                    codeId: colText(stmt, 1),
                    parentId: colText(stmt, 2),
                    titre: colText(stmt, 3),
                    etat: colText(stmt, 4),
                    dateDebut: colText(stmt, 5),
                    dateFin: colText(stmt, 6),
                    ordre: colInt(stmt, 7),
                    childSectionCount: 0,
                    articleCount: 0
                )
            }
        }
        return nil
    }

    func getSectionDetail(codeId: String, sectionId: String, date: String, showAbrogated: Bool) -> SectionDetail? {
        guard let section = getSectionById(sectionId) else { return nil }
        let code = getCode(id: codeId)

        var breadcrumb: [BreadcrumbNode] = []
        var curr: SectionItem? = section
        var guardCount = 0
        while let c = curr, guardCount < 15 {
            breadcrumb.insert(BreadcrumbNode(id: c.id, titre: c.titre), at: 0)
            if c.parentId == codeId { break }
            curr = getSectionById(c.parentId)
            guardCount += 1
        }

        let childSections = getSections(codeId: codeId, parentId: sectionId, date: date, showAbrogated: showAbrogated)

        let artSql = """
        SELECT id, code_id, COALESCE(section_id, ''), num, num_norm, version_group,
               COALESCE(etat, ''), COALESCE(date_debut, ''), COALESCE(date_fin, ''),
               COALESCE(texte_html, ''), COALESCE(texte_plain, ''), COALESCE(nota_html, ''),
               COALESCE(ordre, 0), COALESCE(chemin_json, '')
        FROM articles
        WHERE section_id = ?
        ORDER BY ordre ASC, num_sort ASC, date_debut DESC
        """
        var articles: [ArticleItem] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, artSql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, sectionId)
            while sqlite3_step(stmt) == SQLITE_ROW {
                articles.append(parseArticleRow(stmt))
            }
        }
        sqlite3_finalize(stmt)

        if !showAbrogated && !date.isEmpty {
            articles = articles.filter { a in
                let deb = a.dateDebut.isEmpty ? "1800-01-01" : a.dateDebut
                let fin = a.dateFin.isEmpty ? "2999-01-01" : a.dateFin
                return deb <= date && (fin == "2999-01-01" || fin > date)
            }
        } else if !date.isEmpty {
            var orderKeys: [String] = []
            var byNum: [String: ArticleItem] = [:]
            for a in articles {
                let deb = a.dateDebut.isEmpty ? "1800-01-01" : a.dateDebut
                let fin = a.dateFin.isEmpty ? "2999-01-01" : a.dateFin
                let matchesDate = deb <= date && (fin == "2999-01-01" || fin > date)
                if byNum[a.numNorm] == nil {
                    orderKeys.append(a.numNorm)
                    byNum[a.numNorm] = a
                } else if matchesDate {
                    byNum[a.numNorm] = a
                }
            }
            articles = orderKeys.compactMap { byNum[$0] }
        }

        return SectionDetail(code: code, section: section, breadcrumb: breadcrumb, childSections: childSections, articles: articles)
    }

    // MARK: - Articles & Chronologie

    private func parseArticleRow(_ stmt: OpaquePointer?) -> ArticleItem {
        ArticleItem(
            id: colText(stmt, 0),
            codeId: colText(stmt, 1),
            sectionId: colText(stmt, 2),
            num: colText(stmt, 3),
            numNorm: colText(stmt, 4),
            versionGroup: colText(stmt, 5),
            etat: colText(stmt, 6),
            dateDebut: colText(stmt, 7),
            dateFin: colText(stmt, 8),
            texteHtml: colText(stmt, 9),
            textePlain: colText(stmt, 10),
            notaHtml: colText(stmt, 11),
            ordre: colInt(stmt, 12),
            cheminJson: colText(stmt, 13)
        )
    }

    private func fetchArticleRaw(id: String) -> ArticleItem? {
        let sql = """
        SELECT id, code_id, COALESCE(section_id, ''), num, num_norm, version_group,
               COALESCE(etat, ''), COALESCE(date_debut, ''), COALESCE(date_fin, ''),
               COALESCE(texte_html, ''), COALESCE(texte_plain, ''), COALESCE(nota_html, ''),
               COALESCE(ordre, 0), COALESCE(chemin_json, '')
        FROM articles WHERE id = ?
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, id)
            if sqlite3_step(stmt) == SQLITE_ROW {
                return parseArticleRow(stmt)
            }
        }
        return nil
    }

    func getArticleDetail(id: String, date: String) -> ArticleDetail? {
        guard let article = fetchArticleRaw(id: id) else { return nil }
        return buildArticleDetail(article: article, date: date)
    }

    func getArticleByNum(codeId: String, num: String, date: String) -> ArticleDetail? {
        let norm = Self.normalizeNum(num)
        let compact = norm.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")

        let sql = """
        SELECT id, code_id, COALESCE(section_id, ''), num, num_norm, version_group,
               COALESCE(etat, ''), COALESCE(date_debut, ''), COALESCE(date_fin, ''),
               COALESCE(texte_html, ''), COALESCE(texte_plain, ''), COALESCE(nota_html, ''),
               COALESCE(ordre, 0), COALESCE(chemin_json, '')
        FROM articles WHERE code_id = ? AND num_norm = ? ORDER BY date_debut DESC
        """
        var candidates: [ArticleItem] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, codeId)
            bindText(stmt, 2, norm)
            while sqlite3_step(stmt) == SQLITE_ROW {
                candidates.append(parseArticleRow(stmt))
            }
        }
        sqlite3_finalize(stmt)

        if candidates.isEmpty && !compact.isEmpty {
            let fuzzySql = """
            SELECT id, code_id, COALESCE(section_id, ''), num, num_norm, version_group,
                   COALESCE(etat, ''), COALESCE(date_debut, ''), COALESCE(date_fin, ''),
                   COALESCE(texte_html, ''), COALESCE(texte_plain, ''), COALESCE(nota_html, ''),
                   COALESCE(ordre, 0), COALESCE(chemin_json, '')
            FROM articles
            WHERE code_id = ? AND REPLACE(REPLACE(num_norm, '.', ''), ' ', '') = ?
            ORDER BY date_debut DESC
            """
            if sqlite3_prepare_v2(db, fuzzySql, -1, &stmt, nil) == SQLITE_OK {
                bindText(stmt, 1, codeId)
                bindText(stmt, 2, compact)
                while sqlite3_step(stmt) == SQLITE_ROW {
                    candidates.append(parseArticleRow(stmt))
                }
            }
            sqlite3_finalize(stmt)
        }

        guard !candidates.isEmpty else { return nil }

        var chosen: ArticleItem?
        if !date.isEmpty {
            chosen = candidates.first { a in
                let deb = a.dateDebut.isEmpty ? "1800-01-01" : a.dateDebut
                let fin = a.dateFin.isEmpty ? "2999-01-01" : a.dateFin
                return deb <= date && (fin == "2999-01-01" || fin > date)
            }
        }
        if chosen == nil {
            chosen = candidates.first(where: { $0.etat == "VIGUEUR" }) ?? candidates.first
        }
        guard let finalArt = chosen else { return nil }
        return buildArticleDetail(article: finalArt, date: date)
    }

    /// Suggestions en temps réel façon Google sur tous les codes activés (ou restreintes à un seul code).
    func suggestArticles(query: String, preferredCodeId: String, restrictToCodeId: String? = nil, date: String, limit: Int = 8) -> [ArticleSuggestion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let norm = Self.normalizeNum(trimmed)
        let compact = norm.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: " ", with: "")
        var results: [ArticleSuggestion] = []
        var seen = Set<String>()

        func makePreview(_ raw: String) -> String {
            let oneLine = raw
                .replacingOccurrences(of: "\n", with: " ")
                .split(whereSeparator: { $0.isWhitespace })
                .joined(separator: " ")
            if oneLine.count <= 95 { return oneLine }
            return String(oneLine.prefix(95)) + "…"
        }

        func appendRow(_ stmt: OpaquePointer?) {
            let codeId = colText(stmt, 1)
            let num = colText(stmt, 4)
            let key = "\(codeId):\(Self.normalizeNum(num))"
            guard !seen.contains(key), results.count < limit else { return }
            seen.insert(key)
            results.append(ArticleSuggestion(
                id: colText(stmt, 0),
                codeId: codeId,
                codeTitre: colText(stmt, 2),
                codeCourt: colText(stmt, 3),
                num: num,
                etat: colText(stmt, 5),
                preview: makePreview(colText(stmt, 6))
            ))
        }

        // Phase 1 : Correspondance par numéro d'article (exacte puis préfixe)
        var stmt: OpaquePointer?
        let codeFilterSql = restrictToCodeId != nil ? "AND a.code_id = ?" : ""
        let numSql = """
        SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''), COALESCE(a.texte_plain, '')
        FROM articles a
        JOIN codes c ON c.id = a.code_id
        WHERE (a.num_norm = ?
           OR a.num_norm LIKE ?
           OR REPLACE(REPLACE(a.num_norm, '.', ''), ' ', '') = ?
           OR REPLACE(REPLACE(a.num_norm, '.', ''), ' ', '') LIKE ?)
           \(codeFilterSql)
        ORDER BY
            CASE
                WHEN a.num_norm = ? OR REPLACE(REPLACE(a.num_norm, '.', ''), ' ', '') = ? THEN 0
                WHEN a.num_norm LIKE ? THEN 1
                ELSE 2
            END,
            CASE WHEN a.code_id = ? THEN 0 ELSE 1 END,
            CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
            a.num_sort ASC,
            a.date_debut DESC
        LIMIT 40
        """
        if sqlite3_prepare_v2(db, numSql, -1, &stmt, nil) == SQLITE_OK {
            var idx: Int32 = 1
            bindText(stmt, idx, norm); idx += 1
            bindText(stmt, idx, "\(norm)%"); idx += 1
            bindText(stmt, idx, compact); idx += 1
            bindText(stmt, idx, "\(compact)%"); idx += 1
            if let restrict = restrictToCodeId {
                bindText(stmt, idx, restrict); idx += 1
            }
            bindText(stmt, idx, norm); idx += 1
            bindText(stmt, idx, compact); idx += 1
            bindText(stmt, idx, "\(norm)%"); idx += 1
            bindText(stmt, idx, preferredCodeId)
            while sqlite3_step(stmt) == SQLITE_ROW && results.count < limit {
                appendRow(stmt)
            }
        }
        sqlite3_finalize(stmt)

        // Phase 2 : Compléter par recherche mots-clés (FTS5 ou LIKE) si ≥ 3 caractères
        let searchNorm = Self.normalizeSearch(trimmed)
        let tokens = searchNorm.split(separator: " ").map(String.init).filter { $0.count >= 2 }
        if results.count < limit && searchNorm.count >= 3 && !tokens.isEmpty {
            if hasFts5, let ftsExpr = buildFtsQuery(raw: trimmed, tokens: tokens) {
                let ftsSql = """
                SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''), COALESCE(a.texte_plain, '')
                FROM articles_fts
                JOIN articles a ON a.id = articles_fts.id
                JOIN codes c ON c.id = a.code_id
                WHERE articles_fts MATCH ? \(codeFilterSql)
                ORDER BY
                    CASE WHEN a.code_id = ? THEN 0 ELSE 1 END,
                    CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
                    bm25(articles_fts)
                LIMIT 25
                """
                if sqlite3_prepare_v2(db, ftsSql, -1, &stmt, nil) == SQLITE_OK {
                    var idx: Int32 = 1
                    bindText(stmt, idx, ftsExpr); idx += 1
                    if let restrict = restrictToCodeId {
                        bindText(stmt, idx, restrict); idx += 1
                    }
                    bindText(stmt, idx, preferredCodeId)
                    while sqlite3_step(stmt) == SQLITE_ROW && results.count < limit {
                        appendRow(stmt)
                    }
                }
                sqlite3_finalize(stmt)
            } else {
                var conds: [String] = []
                for _ in tokens { conds.append("a.texte_search LIKE ?") }
                if restrictToCodeId != nil { conds.append("a.code_id = ?") }
                let likeSql = """
                SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''), COALESCE(a.texte_plain, '')
                FROM articles a
                JOIN codes c ON c.id = a.code_id
                WHERE \(conds.joined(separator: " AND "))
                ORDER BY
                    CASE WHEN a.code_id = ? THEN 0 ELSE 1 END,
                    CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
                    a.num_sort ASC
                LIMIT 25
                """
                if sqlite3_prepare_v2(db, likeSql, -1, &stmt, nil) == SQLITE_OK {
                    var idx: Int32 = 1
                    for t in tokens { bindText(stmt, idx, "%\(t)%"); idx += 1 }
                    if let restrict = restrictToCodeId {
                        bindText(stmt, idx, restrict); idx += 1
                    }
                    bindText(stmt, idx, preferredCodeId)
                    while sqlite3_step(stmt) == SQLITE_ROW && results.count < limit {
                        appendRow(stmt)
                    }
                }
                sqlite3_finalize(stmt)
            }
        }

        _ = date
        return results
    }

    func getArticleAtDate(articleId: String, date: String) -> (foundAtDate: Bool, detail: ArticleDetail)? {
        guard let current = getArticleDetail(id: articleId, date: date) else { return nil }
        if let matching = current.versions.first(where: { v in
            let deb = v.dateDebut.isEmpty ? "1800-01-01" : v.dateDebut
            let fin = v.dateFin.isEmpty ? "2999-01-01" : v.dateFin
            return deb <= date && (fin == "2999-01-01" || fin > date)
        }) {
            if let target = getArticleDetail(id: matching.id, date: date) {
                return (true, target)
            }
        }
        return (false, current)
    }

    private func buildArticleDetail(article: ArticleItem, date: String) -> ArticleDetail {
        let code = getCode(id: article.codeId)

        // 1. Linked version IDs
        var linkedIds: [String] = []
        var stmt: OpaquePointer?
        let linkSql = """
        SELECT DISTINCT version_id FROM article_versions WHERE article_id = ?
        UNION
        SELECT DISTINCT article_id FROM article_versions WHERE version_id = ?
        """
        if sqlite3_prepare_v2(db, linkSql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, article.id)
            bindText(stmt, 2, article.id)
            while sqlite3_step(stmt) == SQLITE_ROW {
                linkedIds.append(colText(stmt, 0))
            }
        }
        sqlite3_finalize(stmt)

        // 2. All versions
        var rawVersions: [(String, String, String, String, String, String, String)] = []
        var verSql = """
        SELECT id, code_id, num, COALESCE(etat, ''), COALESCE(date_debut, ''), COALESCE(date_fin, ''), COALESCE(texte_plain, '')
        FROM articles
        WHERE version_group = ? OR (code_id = ? AND num_norm = ?)
        """
        if !linkedIds.isEmpty {
            let placeholders = Array(repeating: "?", count: linkedIds.count).joined(separator: ",")
            verSql += " OR id IN (\(placeholders))"
        }
        verSql += " ORDER BY date_debut DESC, id DESC"

        if sqlite3_prepare_v2(db, verSql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, article.versionGroup)
            bindText(stmt, 2, article.codeId)
            bindText(stmt, 3, article.numNorm)
            for (i, lid) in linkedIds.enumerated() {
                bindText(stmt, Int32(4 + i), lid)
            }
            while sqlite3_step(stmt) == SQLITE_ROW {
                rawVersions.append((
                    colText(stmt, 0), colText(stmt, 1), colText(stmt, 2),
                    colText(stmt, 3), colText(stmt, 4), colText(stmt, 5), colText(stmt, 6)
                ))
            }
        }
        sqlite3_finalize(stmt)

        let versions: [ArticleVersion] = rawVersions.map { v in
            let mod = fetchPrimaryModifier(articleId: v.0)
            return ArticleVersion(
                id: v.0, codeId: v.1, num: v.2, etat: v.3,
                dateDebut: v.4, dateFin: v.5, textePlain: v.6, modifier: mod
            )
        }

        // 3. Liens
        var liens: [ArticleLien] = []
        let liensSql = "SELECT id, COALESCE(type_lien, ''), COALESCE(libelle, ''), COALESCE(cible_id, ''), COALESCE(date_signa, '') FROM liens WHERE article_id = ? ORDER BY type_lien, date_signa DESC"
        if sqlite3_prepare_v2(db, liensSql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, article.id)
            while sqlite3_step(stmt) == SQLITE_ROW {
                liens.append(ArticleLien(
                    id: colInt(stmt, 0),
                    typeLien: colText(stmt, 1),
                    libelle: colText(stmt, 2),
                    cibleId: colText(stmt, 3),
                    dateSigna: colText(stmt, 4)
                ))
            }
        }
        sqlite3_finalize(stmt)

        // 4. Breadcrumb
        var breadcrumb: [BreadcrumbNode] = []
        if let data = article.cheminJson.data(using: .utf8),
           let parsed = try? JSONDecoder().decode([BreadcrumbNode].self, from: data) {
            breadcrumb = parsed
        }
        if breadcrumb.isEmpty && !article.sectionId.isEmpty {
            var curr = getSectionById(article.sectionId)
            var guardCount = 0
            while let c = curr, guardCount < 15 {
                breadcrumb.insert(BreadcrumbNode(id: c.id, titre: c.titre), at: 0)
                if c.parentId == article.codeId { break }
                curr = getSectionById(c.parentId)
                guardCount += 1
            }
        }

        // 5. Adjacent articles
        let (prevArt, nextArt) = fetchAdjacent(article: article, date: date)

        return ArticleDetail(
            article: article,
            code: code,
            breadcrumb: breadcrumb,
            versions: versions,
            liens: liens,
            prevArticle: prevArt,
            nextArticle: nextArt
        )
    }

    private func fetchPrimaryModifier(articleId: String) -> String {
        let sql = """
        SELECT COALESCE(type_lien, ''), COALESCE(libelle, '') FROM liens
        WHERE article_id = ? AND type_lien IN ('MODIFICATION', 'CREATION', 'ABROGATION', 'CODIFICATION', 'TRANSFERT')
        ORDER BY CASE type_lien
            WHEN 'ABROGATION' THEN 1
            WHEN 'MODIFICATION' THEN 2
            WHEN 'CREATION' THEN 3
            ELSE 4 END
        LIMIT 1
        """
        var stmt: OpaquePointer?
        defer { sqlite3_finalize(stmt) }
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, articleId)
            if sqlite3_step(stmt) == SQLITE_ROW {
                let t = colText(stmt, 0)
                let l = colText(stmt, 1)
                return l.isEmpty ? t : "\(t) — \(l)"
            }
        }
        return ""
    }

    private func fetchAdjacent(article: ArticleItem, date: String) -> (AdjacentArticle?, AdjacentArticle?) {
        let sql = """
        SELECT id, num, COALESCE(date_debut, ''), COALESCE(date_fin, '')
        FROM articles
        WHERE code_id = ? AND section_id = ?
        ORDER BY ordre ASC, num_sort ASC, date_debut DESC
        """
        var siblings: [(String, String, String, String)] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, article.codeId)
            bindText(stmt, 2, article.sectionId)
            while sqlite3_step(stmt) == SQLITE_ROW {
                siblings.append((colText(stmt, 0), colText(stmt, 1), colText(stmt, 2), colText(stmt, 3)))
            }
        }
        sqlite3_finalize(stmt)

        var filtered: [AdjacentArticle] = []
        var seenNums = Set<String>()
        for s in siblings {
            let deb = s.2.isEmpty ? "1800-01-01" : s.2
            let fin = s.3.isEmpty ? "2999-01-01" : s.3
            let okDate = date.isEmpty || (deb <= date && (fin == "2999-01-01" || fin > date))
            if s.0 == article.id || (okDate && !seenNums.contains(s.1)) {
                filtered.append(AdjacentArticle(id: s.0, num: s.1))
                seenNums.insert(s.1)
            }
        }

        guard let idx = filtered.firstIndex(where: { $0.id == article.id }) else { return (nil, nil) }
        let prev = idx > 0 ? filtered[idx - 1] : nil
        let next = idx < filtered.count - 1 ? filtered[idx + 1] : nil
        return (prev, next)
    }

    // MARK: - Search

    func search(query: String, codeId: String, status: SearchStatusFilter, date: String, limit: Int = 60) -> SearchResultSet {
        let qRaw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qRaw.isEmpty else {
            return SearchResultSet(query: qRaw, exactMatches: [], textMatches: [], tokens: [])
        }

        let numNorm = Self.normalizeNum(qRaw)
        let searchNorm = Self.normalizeSearch(qRaw)
        let tokens = searchNorm.split(separator: " ").map(String.init).filter { !$0.isEmpty }

        var conds: [String] = []
        var baseParams: [String] = []

        if codeId != "ALL" {
            conds.append("a.code_id = ?")
            baseParams.append(codeId)
        }
        switch status {
        case .vigueurDate:
            conds.append("(COALESCE(a.date_debut, '1800-01-01') <= ? AND (a.date_fin IS NULL OR a.date_fin = '' OR a.date_fin = '2999-01-01' OR a.date_fin > ?))")
            baseParams.append(date)
            baseParams.append(date)
        case .vigueur:
            conds.append("a.etat = 'VIGUEUR'")
        case .abroge:
            conds.append("a.etat IN ('ABROGE', 'MODIFIE', 'PERIME')")
        case .all:
            break
        }

        // 1. Exact article number match
        var exactConds = conds
        exactConds.append("(a.num_norm = ? OR a.num_norm LIKE ?)")
        let exactSql = """
        SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''),
               COALESCE(a.date_debut, ''), COALESCE(a.date_fin, ''), COALESCE(a.texte_plain, '')
        FROM articles a
        JOIN codes c ON c.id = a.code_id
        WHERE \(exactConds.joined(separator: " AND "))
        ORDER BY CASE WHEN a.num_norm = ? THEN 0 ELSE 1 END,
                 CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
                 a.date_debut DESC
        LIMIT 25
        """
        var exactMatches: [SearchHit] = []
        var stmt: OpaquePointer?
        if sqlite3_prepare_v2(db, exactSql, -1, &stmt, nil) == SQLITE_OK {
            var bindIdx: Int32 = 1
            for p in baseParams { bindText(stmt, bindIdx, p); bindIdx += 1 }
            bindText(stmt, bindIdx, numNorm); bindIdx += 1
            bindText(stmt, bindIdx, "\(numNorm)-%"); bindIdx += 1
            bindText(stmt, bindIdx, numNorm)
            while sqlite3_step(stmt) == SQLITE_ROW {
                exactMatches.append(parseSearchRow(stmt))
            }
        }
        sqlite3_finalize(stmt)

        // 2. Full-text search (FTS5 with phrase support when available, LIKE fallback otherwise)
        var textMatches: [SearchHit] = []
        if !tokens.isEmpty {
            if hasFts5, let ftsExpr = buildFtsQuery(raw: qRaw, tokens: tokens) {
                var allConds = conds
                allConds.append("articles_fts MATCH ?")
                let ftsSql = """
                SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''),
                       COALESCE(a.date_debut, ''), COALESCE(a.date_fin, ''), COALESCE(a.texte_plain, '')
                FROM articles_fts
                JOIN articles a ON a.id = articles_fts.id
                JOIN codes c ON c.id = a.code_id
                WHERE \(allConds.joined(separator: " AND "))
                ORDER BY CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
                         bm25(articles_fts),
                         a.date_debut DESC
                LIMIT ?
                """
                if sqlite3_prepare_v2(db, ftsSql, -1, &stmt, nil) == SQLITE_OK {
                    var bindIdx: Int32 = 1
                    for p in baseParams { bindText(stmt, bindIdx, p); bindIdx += 1 }
                    bindText(stmt, bindIdx, ftsExpr); bindIdx += 1
                    sqlite3_bind_int(stmt, bindIdx, Int32(limit))
                    while sqlite3_step(stmt) == SQLITE_ROW {
                        textMatches.append(parseSearchRow(stmt))
                    }
                }
                sqlite3_finalize(stmt)
            }

            if textMatches.isEmpty {
                var allConds = conds
                for _ in tokens { allConds.append("a.texte_search LIKE ?") }
                let textSql = """
                SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''),
                       COALESCE(a.date_debut, ''), COALESCE(a.date_fin, ''), COALESCE(a.texte_plain, '')
                FROM articles a
                JOIN codes c ON c.id = a.code_id
                WHERE \(allConds.joined(separator: " AND "))
                ORDER BY CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
                         a.date_debut DESC, a.num_sort ASC
                LIMIT ?
                """
                if sqlite3_prepare_v2(db, textSql, -1, &stmt, nil) == SQLITE_OK {
                    var bindIdx: Int32 = 1
                    for p in baseParams { bindText(stmt, bindIdx, p); bindIdx += 1 }
                    for t in tokens { bindText(stmt, bindIdx, "%\(t)%"); bindIdx += 1 }
                    sqlite3_bind_int(stmt, bindIdx, Int32(limit))
                    while sqlite3_step(stmt) == SQLITE_ROW {
                        textMatches.append(parseSearchRow(stmt))
                    }
                }
                sqlite3_finalize(stmt)
            }
        }

        let exactIds = Set(exactMatches.map(\.id))
        let dedupText = textMatches.filter { !exactIds.contains($0.id) }
        return SearchResultSet(query: qRaw, exactMatches: exactMatches, textMatches: dedupText, tokens: tokens)
    }

    private func buildFtsQuery(raw: String, tokens: [String]) -> String? {
        var parts: [String] = []
        let pattern = "\"([^\"]+)\""
        var remainder = raw
        if let regex = try? NSRegularExpression(pattern: pattern) {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                let phrase = Self.normalizeSearch(ns.substring(with: m.range(at: 1)))
                if !phrase.isEmpty {
                    parts.insert("\"\(phrase)\"", at: 0)
                }
                remainder = (remainder as NSString).replacingCharacters(in: m.range, with: " ")
            }
        }
        let extraTokens = Self.normalizeSearch(remainder)
            .split(separator: " ")
            .map(String.init)
            .filter { !$0.isEmpty }
        for t in extraTokens {
            let safe = t.replacingOccurrences(of: "\"", with: "")
            if !safe.isEmpty {
                parts.append("\"\(safe)\"*")
            }
        }
        if parts.isEmpty {
            parts = tokens.map { "\"\($0.replacingOccurrences(of: "\"", with: ""))\"*" }
        }
        return parts.isEmpty ? nil : parts.joined(separator: " AND ")
    }

    private func parseSearchRow(_ stmt: OpaquePointer?) -> SearchHit {
        SearchHit(
            id: colText(stmt, 0),
            codeId: colText(stmt, 1),
            codeTitre: colText(stmt, 2),
            titreCourt: colText(stmt, 3),
            num: colText(stmt, 4),
            etat: colText(stmt, 5),
            dateDebut: colText(stmt, 6),
            dateFin: colText(stmt, 7),
            textePlain: colText(stmt, 8)
        )
    }
}
