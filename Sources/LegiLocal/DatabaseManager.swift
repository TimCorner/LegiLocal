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
        if FileManager.default.isWritableFile(atPath: path) {
            ensureBacklinkIndexesIfNeeded(path: path)
        }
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

    private func ensureBacklinkIndexesIfNeeded(path: String) {
        var rw: OpaquePointer?
        guard sqlite3_open_v2(path, &rw, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK, let rwDb = rw else {
            if let rw = rw { sqlite3_close(rw) }
            return
        }
        defer { sqlite3_close(rwDb) }

        var checkStmt: OpaquePointer?
        var hasCibleIdx = false
        var hasCidNumIdx = false
        if sqlite3_prepare_v2(rwDb, "SELECT name FROM sqlite_master WHERE type = 'index' AND name IN ('idx_liens_cible', 'idx_liens_cible_cid_num')", -1, &checkStmt, nil) == SQLITE_OK {
            while sqlite3_step(checkStmt) == SQLITE_ROW {
                if let cStr = sqlite3_column_text(checkStmt, 0) {
                    let name = String(cString: cStr)
                    if name == "idx_liens_cible" { hasCibleIdx = true }
                    if name == "idx_liens_cible_cid_num" { hasCidNumIdx = true }
                }
            }
        }
        sqlite3_finalize(checkStmt)

        if !hasCibleIdx {
            sqlite3_exec(rwDb, "CREATE INDEX IF NOT EXISTS idx_liens_cible ON liens(cible_id)", nil, nil, nil)
        }
        if !hasCidNumIdx {
            sqlite3_exec(rwDb, "CREATE INDEX IF NOT EXISTS idx_liens_cible_cid_num ON liens(cible_cid, cible_num)", nil, nil, nil)
        }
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
        let articles = getSectionArticles(sectionId: sectionId, date: date, showAbrogated: showAbrogated)

        return SectionDetail(code: code, section: section, breadcrumb: breadcrumb, childSections: childSections, articles: articles)
    }

    func getSectionArticles(sectionId: String, date: String, showAbrogated: Bool) -> [ArticleItem] {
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
        return articles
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

        // Phase 1b : Si la requête correspond à un ancien numéro (ex. 1382, 1134), proposer aussi le successeur en vigueur
        let filiationCode = restrictToCodeId ?? preferredCodeId
        let filiationSuccs = ArticleFiliation.staticMatches(codeId: filiationCode, numNorm: norm)
            .filter { $0.direction == .successor }
        if !filiationSuccs.isEmpty && results.count < limit {
            let succSql = """
            SELECT a.id, a.code_id, c.titre, c.titre_court, a.num, COALESCE(a.etat, ''), COALESCE(a.texte_plain, '')
            FROM articles a
            JOIN codes c ON c.id = a.code_id
            WHERE a.code_id = ? AND a.num_norm = ?
            ORDER BY CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END, a.date_debut DESC
            LIMIT 1
            """
            for succ in filiationSuccs where results.count < limit {
                if sqlite3_prepare_v2(db, succSql, -1, &stmt, nil) == SQLITE_OK {
                    bindText(stmt, 1, filiationCode)
                    bindText(stmt, 2, Self.normalizeNum(succ.targetNum))
                    while sqlite3_step(stmt) == SQLITE_ROW && results.count < limit {
                        appendRow(stmt)
                    }
                }
                sqlite3_finalize(stmt)
            }
        }

        // Phase 2 : Compléter par recherche mots-clés (FTS5 ou LIKE) si ≥ 3 caractères
        let searchNorm = Self.normalizeSearch(trimmed)
        let tokens = searchNorm.split(separator: " ").map(String.init).filter { $0.count >= 2 }
        if results.count < limit && searchNorm.count >= 3 && !tokens.isEmpty {
            if hasFts5, let ftsBuilt = buildFtsQuery(raw: trimmed, tokens: tokens) {
                let ftsExpr = ftsBuilt.query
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

        // 3. Liens résolus (inter-codes inclus)
        var liens: [ArticleLien] = []
        let liensSql = """
        SELECT l.id,
               COALESCE(l.type_lien, ''),
               COALESCE(l.libelle, ''),
               COALESCE(l.cible_id, ''),
               COALESCE(l.date_signa, ''),
               COALESCE(l.sens, ''),
               COALESCE(l.cible_cid, ''),
               COALESCE(l.cible_num, ''),
               COALESCE(ta.id, ''),
               COALESCE(ta.code_id, ''),
               COALESCE(tc.titre_court, '')
        FROM liens l
        LEFT JOIN articles ta ON ta.id = l.cible_id
        LEFT JOIN codes tc ON tc.id = COALESCE(ta.code_id, l.cible_cid)
        WHERE l.article_id = ?
        ORDER BY l.type_lien, l.date_signa DESC
        """
        if sqlite3_prepare_v2(db, liensSql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, article.id)
            while sqlite3_step(stmt) == SQLITE_ROW {
                let rawTargetArtId = colText(stmt, 8)
                let rawTargetCodeId = colText(stmt, 9)
                let rawTargetCodeCourt = colText(stmt, 10)
                let cibleCid = colText(stmt, 6)
                let cibleNum = colText(stmt, 7)

                let resolvedArtId: String? = rawTargetArtId.isEmpty ? nil : rawTargetArtId
                let resolvedCodeId: String?
                if !rawTargetCodeId.isEmpty {
                    resolvedCodeId = rawTargetCodeId
                } else if !rawTargetCodeCourt.isEmpty && !cibleCid.isEmpty && !cibleNum.isEmpty {
                    resolvedCodeId = cibleCid
                } else {
                    resolvedCodeId = nil
                }
                let resolvedCodeCourt: String? = rawTargetCodeCourt.isEmpty ? nil : rawTargetCodeCourt

                liens.append(ArticleLien(
                    id: colInt(stmt, 0),
                    typeLien: colText(stmt, 1),
                    libelle: colText(stmt, 2),
                    cibleId: colText(stmt, 3),
                    dateSigna: colText(stmt, 4),
                    sens: colText(stmt, 5),
                    cibleCid: cibleCid,
                    cibleNum: cibleNum,
                    resolvedArticleId: resolvedArtId,
                    resolvedCodeId: resolvedCodeId,
                    resolvedCodeCourt: resolvedCodeCourt
                ))
            }
        }
        sqlite3_finalize(stmt)

        // 3b. Rétroliens (« Cité par… »)
        let backlinks = fetchBacklinks(for: article, date: date)

        // 3c. Filiations / concordances d'anciens numéros
        let filiations = fetchFiliations(for: article, liens: liens, date: date)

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
            nextArticle: nextArt,
            backlinks: backlinks,
            filiations: filiations
        )
    }

    private func fetchBacklinks(for article: ArticleItem, date: String, limit: Int = 60) -> [ArticleBacklink] {
        let sql = """
        SELECT a.id, a.code_id, c.titre_court, a.num, a.num_norm, COALESCE(a.etat, ''),
               COALESCE(a.date_debut, ''), COALESCE(a.date_fin, ''), COALESCE(l.type_lien, '')
        FROM liens l
        JOIN articles a ON a.id = l.article_id
        JOIN codes c ON c.id = a.code_id
        WHERE (l.cible_id = ? OR (l.cible_cid = ? AND l.cible_num = ?))
          AND a.id != ?
          AND NOT (a.code_id = ? AND a.num_norm = ?)
        ORDER BY CASE WHEN a.etat = 'VIGUEUR' THEN 0 ELSE 1 END,
                 a.code_id, a.num_sort ASC, a.date_debut DESC
        LIMIT 200
        """
        var stmt: OpaquePointer?
        var candidates: [ArticleBacklink] = []
        var seenKeys = Set<String>()

        if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
            bindText(stmt, 1, article.id)
            bindText(stmt, 2, article.codeId)
            bindText(stmt, 3, article.num)
            bindText(stmt, 4, article.id)
            bindText(stmt, 5, article.codeId)
            bindText(stmt, 6, article.numNorm)

            while sqlite3_step(stmt) == SQLITE_ROW && candidates.count < limit {
                let id = colText(stmt, 0)
                let codeId = colText(stmt, 1)
                let codeCourt = colText(stmt, 2)
                let num = colText(stmt, 3)
                let numNorm = colText(stmt, 4)
                let etat = colText(stmt, 5)
                let typeLien = colText(stmt, 8)
                let key = "\(codeId):\(numNorm)"
                guard !seenKeys.contains(key) else { continue }
                seenKeys.insert(key)
                candidates.append(ArticleBacklink(
                    id: id,
                    codeId: codeId,
                    codeCourt: codeCourt,
                    num: num,
                    etat: etat,
                    typeLien: typeLien
                ))
            }
        }
        sqlite3_finalize(stmt)
        _ = date
        return candidates
    }

    private func fetchFiliations(for article: ArticleItem, liens: [ArticleLien], date: String) -> [ArticleFiliationItem] {
        var items: [ArticleFiliationItem] = []
        var seen = Set<String>()

        func resolveLocalArticle(codeId: String, num: String) -> (id: String, num: String)? {
            let norm = Self.normalizeNum(num)
            let sql = """
            SELECT id, num FROM articles
            WHERE code_id = ? AND num_norm = ?
            ORDER BY CASE WHEN etat = 'VIGUEUR' THEN 0 ELSE 1 END, date_debut DESC
            LIMIT 1
            """
            var stmt: OpaquePointer?
            defer { sqlite3_finalize(stmt) }
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                bindText(stmt, 1, codeId)
                bindText(stmt, 2, norm)
                if sqlite3_step(stmt) == SQLITE_ROW {
                    return (colText(stmt, 0), colText(stmt, 1))
                }
            }
            return nil
        }

        // 1. Table curatée (réforme obligations 2016)
        let codeCourtFallback = ArticleFiliation.codeCourt(for: article.codeId)
        for m in ArticleFiliation.staticMatches(codeId: article.codeId, numNorm: article.numNorm) {
            let key = "\(article.codeId):\(Self.normalizeNum(m.targetNum))"
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            let resolved = resolveLocalArticle(codeId: article.codeId, num: m.targetNum)
            items.append(ArticleFiliationItem(
                id: "static:\(key)",
                direction: m.direction,
                targetCodeId: article.codeId,
                targetCodeCourt: codeCourtFallback,
                targetNum: resolved?.num ?? m.targetNum,
                targetArticleId: resolved?.id,
                note: m.note
            ))
        }

        // 2. Liens DILA de filiation / concordance (CONCORDE, TRANSFERT, DEPLACE, CODIFICATION)
        let filiationTypes = Set(["CONCORDE", "TRANSFERT", "DEPLACE", "CODIFICATION", "CONCORDANCE"])
        for lien in liens where filiationTypes.contains(lien.typeLien.uppercased()) {
            guard let targetCodeId = lien.resolvedCodeId, !targetCodeId.isEmpty else { continue }
            let targetNum = !lien.cibleNum.isEmpty ? lien.cibleNum : ""
            let targetArtId = lien.resolvedArticleId
            guard targetArtId != nil || !targetNum.isEmpty else { continue }
            let key = "\(targetCodeId):\(Self.normalizeNum(targetNum.isEmpty ? lien.cibleId : targetNum))"
            guard !seen.contains(key) else { continue }
            if targetCodeId == article.codeId && Self.normalizeNum(targetNum) == article.numNorm {
                continue
            }
            seen.insert(key)

            let direction: ArticleFiliationItem.Direction
            let upperSens = lien.sens.uppercased()
            if upperSens == "SOURCE" {
                direction = .predecessor
            } else if upperSens == "CIBLE" {
                direction = .successor
            } else {
                direction = .concordance
            }

            let court = lien.resolvedCodeCourt ?? ArticleFiliation.codeCourt(for: targetCodeId)
            items.append(ArticleFiliationItem(
                id: "lien:\(lien.id)",
                direction: direction,
                targetCodeId: targetCodeId,
                targetCodeCourt: court,
                targetNum: targetNum.isEmpty ? lien.libelle : targetNum,
                targetArticleId: targetArtId,
                note: lien.libelle
            ))
        }

        _ = date
        return items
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

    func search(
        query: String,
        codeId: String,
        status: SearchStatusFilter,
        date: String,
        sectionId: String? = nil,
        sectionTitle: String? = nil,
        limit: Int = 60
    ) -> SearchResultSet {
        let qRaw = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !qRaw.isEmpty else {
            return SearchResultSet(query: qRaw, exactMatches: [], textMatches: [], tokens: [], sectionScopeTitle: sectionTitle)
        }

        let numNorm = Self.normalizeNum(qRaw)
        let ftsBuilt = buildFtsQuery(raw: qRaw, tokens: Self.normalizeSearch(qRaw).split(separator: " ").map(String.init).filter { !$0.isEmpty })
        let positiveTokens = ftsBuilt?.positiveTokens ?? Self.normalizeSearch(qRaw).split(separator: " ").map(String.init).filter { !$0.isEmpty }
        let searchTokens = positiveTokens

        var conds: [String] = []
        var baseParams: [String] = []

        if codeId != "ALL" {
            conds.append("a.code_id = ?")
            baseParams.append(codeId)
        }
        if let secId = sectionId, !secId.isEmpty {
            conds.append("(a.section_id = ? OR a.chemin_json LIKE ?)")
            baseParams.append(secId)
            baseParams.append("%\"id\":\"\(secId)\"%")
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
                exactMatches.append(parseSearchRow(stmt, tokens: searchTokens))
            }
        }
        sqlite3_finalize(stmt)

        // 2. Full-text search (FTS5 with advanced operators OR / -exclusion / "phrase" / NEAR/n, LIKE fallback)
        var textMatches: [SearchHit] = []
        if !searchTokens.isEmpty {
            if hasFts5, let ftsExpr = ftsBuilt?.query {
                func runFts(expr: String) -> [SearchHit] {
                    var rows: [SearchHit] = []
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
                    var localStmt: OpaquePointer?
                    if sqlite3_prepare_v2(db, ftsSql, -1, &localStmt, nil) == SQLITE_OK {
                        var bindIdx: Int32 = 1
                        for p in baseParams { bindText(localStmt, bindIdx, p); bindIdx += 1 }
                        bindText(localStmt, bindIdx, expr); bindIdx += 1
                        sqlite3_bind_int(localStmt, bindIdx, Int32(limit))
                        while sqlite3_step(localStmt) == SQLITE_ROW {
                            rows.append(parseSearchRow(localStmt, tokens: searchTokens))
                        }
                    }
                    sqlite3_finalize(localStmt)
                    return rows
                }

                textMatches = runFts(expr: ftsExpr)
                if textMatches.isEmpty && ftsExpr.contains("NEAR(") {
                    let simpleAnd = searchTokens.map { "\"\($0)\"*" }.joined(separator: " AND ")
                    textMatches = runFts(expr: simpleAnd)
                }
            }

            if textMatches.isEmpty {
                var allConds = conds
                for _ in searchTokens { allConds.append("a.texte_search LIKE ?") }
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
                    for t in searchTokens { bindText(stmt, bindIdx, "%\(t)%"); bindIdx += 1 }
                    sqlite3_bind_int(stmt, bindIdx, Int32(limit))
                    while sqlite3_step(stmt) == SQLITE_ROW {
                        textMatches.append(parseSearchRow(stmt, tokens: searchTokens))
                    }
                }
                sqlite3_finalize(stmt)
            }
        }

        let exactIds = Set(exactMatches.map(\.id))
        let dedupText = textMatches.filter { !exactIds.contains($0.id) }
        return SearchResultSet(
            query: qRaw,
            exactMatches: exactMatches,
            textMatches: dedupText,
            tokens: searchTokens,
            sectionScopeTitle: (sectionId != nil && !(sectionId ?? "").isEmpty) ? sectionTitle : nil
        )
    }

    private func buildFtsQuery(raw: String, tokens: [String]) -> (query: String, positiveTokens: [String])? {
        var positives: [String] = []
        var positiveTerms: [String] = []
        var negativeTerms: [String] = []

        // 1. Extraire les expressions exactes entre guillemets
        var remainder = raw
        if let regex = try? NSRegularExpression(pattern: "\"([^\"]+)\"") {
            let ns = raw as NSString
            let matches = regex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                let phrase = Self.normalizeSearch(ns.substring(with: m.range(at: 1)))
                if !phrase.isEmpty {
                    positiveTerms.insert("\"\(phrase)\"", at: 0)
                    let pToks = phrase.split(separator: " ").map(String.init)
                    positives.append(contentsOf: pToks)
                }
                remainder = (remainder as NSString).replacingCharacters(in: m.range, with: " ")
            }
        }

        // 2. Détecter les motifs NEAR/n (ex. "faute NEAR/5 dommage")
        if let nearRegex = try? NSRegularExpression(pattern: #"(\S+)\s+NEAR/(\d{1,2})\s+(\S+)"#, options: [.caseInsensitive]) {
            let ns = remainder as NSString
            let matches = nearRegex.matches(in: remainder, range: NSRange(location: 0, length: ns.length))
            for m in matches.reversed() {
                let a = Self.normalizeSearch(ns.substring(with: m.range(at: 1))).replacingOccurrences(of: "\"", with: "")
                let dist = max(1, min(30, Int(ns.substring(with: m.range(at: 2))) ?? 5))
                let b = Self.normalizeSearch(ns.substring(with: m.range(at: 3))).replacingOccurrences(of: "\"", with: "")
                if !a.isEmpty && !b.isEmpty {
                    positiveTerms.insert("NEAR(\"\(a)\" \"\(b)\", \(dist))", at: 0)
                    positives.append(a)
                    positives.append(b)
                }
                remainder = (remainder as NSString).replacingCharacters(in: m.range, with: " ")
            }
        }

        // 3. Analyser les autres termes (supporte OR/OU et -exclusion)
        let rawPieces = remainder
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }

        var pendingOp = "AND"
        var exprParts: [String] = positiveTerms

        for piece in rawPieces {
            let upper = piece.uppercased()
            if upper == "OR" || upper == "OU" {
                pendingOp = "OR"
                continue
            }
            if upper == "AND" || upper == "ET" {
                pendingOp = "AND"
                continue
            }
            if piece.hasPrefix("-") && piece.count >= 2 {
                let negRaw = String(piece.dropFirst())
                let negNorm = Self.normalizeSearch(negRaw).replacingOccurrences(of: "\"", with: "")
                if !negNorm.isEmpty {
                    negativeTerms.append("\"\(negNorm)\"*")
                }
                continue
            }
            let norm = Self.normalizeSearch(piece).replacingOccurrences(of: "\"", with: "")
            guard !norm.isEmpty else { continue }
            for sub in norm.split(separator: " ").map(String.init) where !sub.isEmpty {
                let term = "\"\(sub)\"*"
                positives.append(sub)
                if exprParts.isEmpty {
                    exprParts.append(term)
                } else {
                    exprParts.append("\(pendingOp) \(term)")
                    pendingOp = "AND"
                }
            }
        }

        if exprParts.isEmpty {
            let fallback = tokens.map { $0.replacingOccurrences(of: "\"", with: "") }.filter { !$0.isEmpty }
            guard !fallback.isEmpty else { return nil }
            positives = fallback
            exprParts = [fallback.map { "\"\($0)\"*" }.joined(separator: " AND ")]
        }

        var query = exprParts.joined(separator: " ")
        if !negativeTerms.isEmpty {
            query += " " + negativeTerms.map { "NOT \($0)" }.joined(separator: " ")
        }

        var uniquePos: [String] = []
        var seenPos = Set<String>()
        for p in positives where !seenPos.contains(p) {
            seenPos.insert(p)
            uniquePos.append(p)
        }
        return (query, uniquePos)
    }

    private func extractContextualSnippet(from text: String, tokens: [String], windowRadius: Int = 110) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty else { return "" }
        guard !tokens.isEmpty, collapsed.count > windowRadius * 2 else {
            return String(collapsed.prefix(260))
        }

        let ns = collapsed as NSString
        var bestRange: NSRange?
        for tok in tokens where tok.count >= 2 {
            let r = ns.range(of: tok, options: [.caseInsensitive, .diacriticInsensitive])
            if r.location != NSNotFound {
                bestRange = r
                break
            }
        }

        guard let match = bestRange else {
            return String(collapsed.prefix(240)) + "…"
        }

        let startLoc = max(0, match.location - windowRadius)
        let endLoc = min(ns.length, match.location + match.length + windowRadius)
        var slice = ns.substring(with: NSRange(location: startLoc, length: endLoc - startLoc))
        if startLoc > 0, let sp = slice.firstIndex(of: " ") {
            slice = String(slice[slice.index(after: sp)...])
        }
        if endLoc < ns.length, let sp = slice.lastIndex(of: " ") {
            slice = String(slice[..<sp])
        }
        let prefix = startLoc > 0 ? "… " : ""
        let suffix = endLoc < ns.length ? " …" : ""
        return "\(prefix)\(slice.trimmingCharacters(in: .whitespaces))\(suffix)"
    }

    private func parseSearchRow(_ stmt: OpaquePointer?, tokens: [String]) -> SearchHit {
        let plain = colText(stmt, 8)
        return SearchHit(
            id: colText(stmt, 0),
            codeId: colText(stmt, 1),
            codeTitre: colText(stmt, 2),
            titreCourt: colText(stmt, 3),
            num: colText(stmt, 4),
            etat: colText(stmt, 5),
            dateDebut: colText(stmt, 6),
            dateFin: colText(stmt, 7),
            textePlain: plain,
            snippet: extractContextualSnippet(from: plain, tokens: tokens)
        )
    }
}
