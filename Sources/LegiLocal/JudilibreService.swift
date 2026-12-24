import Foundation

// MARK: - Judilibre API Configuration

enum JudilibreAuthMode: String, CaseIterable, Identifiable, Codable {
    case keyId = "KEY_ID"
    case oauth2 = "OAUTH2"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .keyId: return "Clé API (KeyId)"
        case .oauth2: return "OAuth2 (Client ID / Secret)"
        }
    }
}

enum JudilibreEnvironment: String, CaseIterable, Identifiable, Codable {
    case production = "PROD"
    case sandbox = "SANDBOX"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .production: return "Production"
        case .sandbox: return "Sandbox (test)"
        }
    }

    var apiBaseURL: String {
        switch self {
        case .production: return "https://api.piste.gouv.fr/cassation/judilibre/v1.0"
        case .sandbox: return "https://sandbox-api.piste.gouv.fr/cassation/judilibre/v1.0"
        }
    }

    var oauthTokenURL: String {
        switch self {
        case .production: return "https://oauth.piste.gouv.fr/api/oauth/token"
        case .sandbox: return "https://sandbox-oauth.piste.gouv.fr/api/oauth/token"
        }
    }
}

struct JudilibreDecision: Identifiable, Codable, Hashable {
    let id: String
    let chamber: String
    let decisionDate: String
    let number: String
    let solution: String
    let publication: [String]
    let summary: String
    let ecli: String

    var formattedChamber: String {
        switch chamber.lowercased() {
        case "civ1": return "Civ. 1re"
        case "civ2": return "Civ. 2e"
        case "civ3": return "Civ. 3e"
        case "comm", "com": return "Com."
        case "soc": return "Soc."
        case "cr", "crim": return "Crim."
        case "pl": return "Ass. plén."
        case "mi": return "Ch. mixte"
        case "allciv": return "Ch. civiles"
        case "other", "": return "Cass."
        default: return chamber.uppercased()
        }
    }

    var formattedCitation: String {
        var parts: [String] = [formattedChamber]
        if !decisionDate.isEmpty {
            parts.append(LegiFormatters.formatDateFr(decisionDate))
        }
        if !number.isEmpty {
            parts.append("n° \(number)")
        }
        return parts.joined(separator: ", ")
    }

    var isPublishedBulletin: Bool {
        publication.contains { p in
            let up = p.uppercased()
            return up == "B" || up == "R" || up == "C" || up.contains("BULLETIN")
        }
    }

    var publicationLabel: String {
        if publication.contains(where: { $0.uppercased() == "R" }) { return "Rapport" }
        if publication.contains(where: { $0.uppercased() == "B" }) { return "Bulletin" }
        if publication.contains(where: { $0.uppercased() == "C" }) { return "Communiqué" }
        return ""
    }

    var officialURL: URL? {
        guard !id.isEmpty else { return nil }
        return URL(string: "https://www.courdecassation.fr/decision/\(id)")
    }

    func toJurisprudenceEntry() -> JurisprudenceEntry {
        var summaryParts: [String] = []
        if !solution.isEmpty { summaryParts.append(solution) }
        if isPublishedBulletin, !publicationLabel.isEmpty { summaryParts.append("Publié au \(publicationLabel)") }
        let body = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if !body.isEmpty { summaryParts.append(body) }
        return JurisprudenceEntry(
            ref: formattedCitation,
            summary: summaryParts.joined(separator: " — ")
        )
    }
}

enum JudilibreError: LocalizedError {
    case notConfigured
    case invalidURL
    case authFailed(String)
    case httpError(Int, String)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "API Judilibre non configurée. Renseignez votre clé PISTE (KeyId ou OAuth2)."
        case .invalidURL:
            return "URL de requête Judilibre invalide."
        case .authFailed(let msg):
            return "Échec d'authentification OAuth2 PISTE : \(msg)"
        case .httpError(let code, let body):
            if code == 401 || code == 403 {
                return "Accès refusé (\(code)). Vérifiez votre clé PISTE et que les CGU de l'API Judilibre sont bien acceptées sur piste.gouv.fr."
            }
            if code == 429 {
                return "Quota PISTE temporairement atteint (429). Réessayez dans quelques instants."
            }
            let snippet = body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(180)
            return "Erreur API Judilibre (\(code))\(snippet.isEmpty ? "" : " : \(snippet)")"
        case .invalidResponse:
            return "Réponse inattendue du serveur Judilibre."
        }
    }
}

// MARK: - Judilibre HTTP Client (URLSession, zero external deps)

actor JudilibreClient {
    struct Credentials: Sendable {
        let authMode: JudilibreAuthMode
        let environment: JudilibreEnvironment
        let keyId: String
        let clientId: String
        let clientSecret: String
    }

    private var cachedToken: String?
    private var tokenExpiry: Date = .distantPast
    private var tokenCacheKey: String = ""

    private static let emTagRegex = try? NSRegularExpression(pattern: "</?em>", options: [.caseInsensitive])
    private static let anyHtmlTagRegex = try? NSRegularExpression(pattern: "<[^>]+>", options: [])

    func searchForArticle(
        codeTitre: String,
        num: String,
        credentials: Credentials,
        pageSize: Int = 12
    ) async throws -> [JudilibreDecision] {
        let query = "\"article \(num)\" \"\(codeTitre)\""
        let items: [URLQueryItem] = [
            URLQueryItem(name: "query", value: query),
            URLQueryItem(name: "jurisdiction", value: "cc"),
            URLQueryItem(name: "operator", value: "and"),
            URLQueryItem(name: "sort", value: "scorepub"),
            URLQueryItem(name: "order", value: "desc"),
            URLQueryItem(name: "page_size", value: String(pageSize)),
            URLQueryItem(name: "resolve_references", value: "true")
        ]
        let data = try await performGET(path: "/search", queryItems: items, credentials: credentials)
        return Self.parseSearchResponse(data).decisions
    }

    func lookupByPourvoi(
        pourvoi: String,
        credentials: Credentials
    ) async throws -> JudilibreDecision? {
        let clean = pourvoi.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let items: [URLQueryItem] = [
            URLQueryItem(name: "query", value: clean),
            URLQueryItem(name: "jurisdiction", value: "cc"),
            URLQueryItem(name: "page_size", value: "3"),
            URLQueryItem(name: "resolve_references", value: "true")
        ]
        let data = try await performGET(path: "/search", queryItems: items, credentials: credentials)
        let parsed = Self.parseSearchResponse(data).decisions
        let normalizedTarget = clean.replacingOccurrences(of: " ", with: "")
        if let exact = parsed.first(where: { $0.number.replacingOccurrences(of: " ", with: "").contains(normalizedTarget) }) {
            return exact
        }
        return parsed.first
    }

    func testConnection(credentials: Credentials) async throws -> Int {
        let items: [URLQueryItem] = [
            URLQueryItem(name: "query", value: "contrat"),
            URLQueryItem(name: "jurisdiction", value: "cc"),
            URLQueryItem(name: "page_size", value: "1")
        ]
        let data = try await performGET(path: "/search", queryItems: items, credentials: credentials)
        return Self.parseSearchResponse(data).total
    }

    // MARK: - Networking

    private func performGET(
        path: String,
        queryItems: [URLQueryItem],
        credentials: Credentials
    ) async throws -> Data {
        guard var comps = URLComponents(string: credentials.environment.apiBaseURL + path) else {
            throw JudilibreError.invalidURL
        }
        comps.queryItems = queryItems
        guard let url = comps.url else {
            throw JudilibreError.invalidURL
        }

        var req = URLRequest(url: url, timeoutInterval: 20)
        req.httpMethod = "GET"
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        switch credentials.authMode {
        case .keyId:
            let key = credentials.keyId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty else { throw JudilibreError.notConfigured }
            req.setValue(key, forHTTPHeaderField: "KeyId")
        case .oauth2:
            let token = try await fetchOAuthToken(credentials: credentials)
            req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw JudilibreError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw JudilibreError.httpError(http.statusCode, body)
        }
        return data
    }

    private func fetchOAuthToken(credentials: Credentials) async throws -> String {
        let cid = credentials.clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let secret = credentials.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cid.isEmpty, !secret.isEmpty else {
            throw JudilibreError.notConfigured
        }

        let key = "\(credentials.environment.rawValue)|\(cid)"
        if tokenCacheKey == key, let tok = cachedToken, Date() < tokenExpiry {
            return tok
        }

        guard let url = URL(string: credentials.environment.oauthTokenURL) else {
            throw JudilibreError.invalidURL
        }

        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")

        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encCid = cid.addingPercentEncoding(withAllowedCharacters: allowed) ?? cid
        let encSecret = secret.addingPercentEncoding(withAllowedCharacters: allowed) ?? secret
        let body = "grant_type=client_credentials&client_id=\(encCid)&client_secret=\(encSecret)&scope=openid"
        req.httpBody = body.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw JudilibreError.invalidResponse
        }
        guard (200...299).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? ""
            throw JudilibreError.authFailed("HTTP \(http.statusCode) — \(errText.prefix(160))")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accessToken = json["access_token"] as? String else {
            throw JudilibreError.authFailed("Jeton OAuth2 absent de la réponse.")
        }
        let expiresIn = (json["expires_in"] as? TimeInterval) ?? 300
        self.cachedToken = accessToken
        self.tokenCacheKey = key
        self.tokenExpiry = Date().addingTimeInterval(max(30, expiresIn - 30))
        return accessToken
    }

    // MARK: - Tolerant JSON Parsing

    private static func parseSearchResponse(_ data: Data) -> (total: Int, decisions: [JudilibreDecision]) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return (0, [])
        }
        let total = (root["total"] as? Int) ?? 0
        guard let rawResults = root["results"] as? [[String: Any]] else {
            return (total, [])
        }

        var decisions: [JudilibreDecision] = []
        decisions.reserveCapacity(rawResults.count)

        for item in rawResults {
            let id = (item["id"] as? String) ?? ""
            guard !id.isEmpty else { continue }

            let chamber = (item["chamber"] as? String) ?? ""
            let decisionDate = (item["decision_date"] as? String) ?? ""

            let number: String
            if let numStr = item["number"] as? String {
                number = numStr
            } else if let numArr = item["number"] as? [String] {
                number = numArr.first ?? ""
            } else {
                number = ""
            }

            let solution = (item["solution"] as? String) ?? ""

            let publication: [String]
            if let pubArr = item["publication"] as? [String] {
                publication = pubArr
            } else if let pubStr = item["publication"] as? String {
                publication = [pubStr]
            } else {
                publication = []
            }

            let ecli = (item["ecli"] as? String) ?? ""

            // Summary: préfère le sommaire officiel, sinon le premier extrait highlight nettoyé
            var summary = ((item["summary"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if summary.isEmpty, let highlights = item["highlights"] as? [String: Any] {
                if let textArr = highlights["text"] as? [String], let first = textArr.first {
                    summary = cleanSnippet(first)
                } else if let sumArr = highlights["summary"] as? [String], let first = sumArr.first {
                    summary = cleanSnippet(first)
                }
            }
            if summary.isEmpty, let themes = item["themes"] as? [String], !themes.isEmpty {
                summary = themes.prefix(4).joined(separator: " · ")
            }

            decisions.append(JudilibreDecision(
                id: id,
                chamber: chamber,
                decisionDate: decisionDate,
                number: number,
                solution: solution,
                publication: publication,
                summary: summary,
                ecli: ecli
            ))
        }
        return (total, decisions)
    }

    private static func cleanSnippet(_ raw: String) -> String {
        var s = raw
        if let em = emTagRegex {
            s = em.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        }
        if let tags = anyHtmlTagRegex {
            s = tags.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: "")
        }
        return s
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
