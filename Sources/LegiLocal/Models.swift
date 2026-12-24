import Foundation

enum LegiCodeID {
    static let civil = "LEGITEXT000006070721"
    static let penal = "LEGITEXT000006070719"
    static let procCivile = "LEGITEXT000006070716"
    static let procPenale = "LEGITEXT000006071154"
    static let commerce = "LEGITEXT000005634379"
    static let travail = "LEGITEXT000006072050"
    static let consommation = "LEGITEXT000006069565"
    static let justiceAdmin = "LEGITEXT000006070933"
}

struct DilaCodeOption: Identifiable, Hashable {
    let id: String
    let titre: String
    let titreCourt: String
    let ordre: Int
    let isDefault: Bool
}

let allDilaCodeOptions: [DilaCodeOption] = [
    DilaCodeOption(id: LegiCodeID.civil, titre: "Code civil", titreCourt: "C. civ.", ordre: 1, isDefault: true),
    DilaCodeOption(id: LegiCodeID.penal, titre: "Code pénal", titreCourt: "C. pén.", ordre: 2, isDefault: true),
    DilaCodeOption(id: LegiCodeID.procCivile, titre: "Code de procédure civile", titreCourt: "CPC", ordre: 3, isDefault: false),
    DilaCodeOption(id: LegiCodeID.procPenale, titre: "Code de procédure pénale", titreCourt: "CPP", ordre: 4, isDefault: false),
    DilaCodeOption(id: LegiCodeID.commerce, titre: "Code de commerce", titreCourt: "C. com.", ordre: 5, isDefault: false),
    DilaCodeOption(id: LegiCodeID.travail, titre: "Code du travail", titreCourt: "C. trav.", ordre: 6, isDefault: false),
    DilaCodeOption(id: LegiCodeID.consommation, titre: "Code de la consommation", titreCourt: "C. consom.", ordre: 7, isDefault: false),
    DilaCodeOption(id: LegiCodeID.justiceAdmin, titre: "Code de justice administrative", titreCourt: "CJA", ordre: 8, isDefault: false)
]

struct CodeItem: Identifiable, Hashable {
    let id: String
    let titre: String
    let titreCourt: String
    let ordre: Int
}

struct SectionItem: Identifiable, Hashable {
    let id: String
    let codeId: String
    let parentId: String
    let titre: String
    let etat: String
    let dateDebut: String
    let dateFin: String
    let ordre: Int
    let childSectionCount: Int
    let articleCount: Int
}

struct BreadcrumbNode: Identifiable, Hashable, Codable {
    let id: String
    let titre: String
}

struct ArticleItem: Identifiable, Hashable {
    let id: String
    let codeId: String
    let sectionId: String
    let num: String
    let numNorm: String
    let versionGroup: String
    let etat: String
    let dateDebut: String
    let dateFin: String
    let texteHtml: String
    let textePlain: String
    let notaHtml: String
    let ordre: Int
    let cheminJson: String
}

struct ArticleVersion: Identifiable, Hashable {
    let id: String
    let codeId: String
    let num: String
    let etat: String
    let dateDebut: String
    let dateFin: String
    let textePlain: String
    let modifier: String
}

struct ArticleLien: Identifiable, Hashable {
    let id: Int
    let typeLien: String
    let libelle: String
    let cibleId: String
    let dateSigna: String
    var sens: String = ""
    var cibleCid: String = ""
    var cibleNum: String = ""
    var resolvedArticleId: String? = nil
    var resolvedCodeId: String? = nil
    var resolvedCodeCourt: String? = nil
}

struct ArticleBacklink: Identifiable, Hashable {
    let id: String
    let codeId: String
    let codeCourt: String
    let num: String
    let etat: String
    let typeLien: String
}

struct ArticleDetail: Equatable {
    let article: ArticleItem
    let code: CodeItem
    let breadcrumb: [BreadcrumbNode]
    let versions: [ArticleVersion]
    let liens: [ArticleLien]
    let prevArticle: AdjacentArticle?
    let nextArticle: AdjacentArticle?
    var backlinks: [ArticleBacklink] = []
    var filiations: [ArticleFiliationItem] = []
}

struct AdjacentArticle: Identifiable, Equatable {
    let id: String
    let num: String
}

struct SectionDetail: Equatable {
    let code: CodeItem
    let section: SectionItem
    let breadcrumb: [BreadcrumbNode]
    let childSections: [SectionItem]
    let articles: [ArticleItem]
}

struct SearchHit: Identifiable, Hashable {
    let id: String
    let codeId: String
    let codeTitre: String
    let titreCourt: String
    let num: String
    let etat: String
    let dateDebut: String
    let dateFin: String
    let textePlain: String
    var snippet: String = ""
}

struct SearchResultSet: Equatable {
    let query: String
    let exactMatches: [SearchHit]
    let textMatches: [SearchHit]
    let tokens: [String]
    var sectionScopeTitle: String? = nil
}

struct CodeStats: Identifiable, Equatable {
    let id: String
    let titre: String
    let titreCourt: String
    let totalVersions: Int
    let vigueurCount: Int
}

struct DatabaseInfo: Equatable {
    let dbPath: String
    let source: String
    let buildDate: String
    let totalVersions: Int
    let uniqueArticles: Int
    let perCode: [CodeStats]

    var isFullDila: Bool { source == "dila_legi" }
}

// MARK: - User Data (Notes, Jurisprudences, Favoris)

struct JurisprudenceEntry: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var ref: String
    var summary: String

    enum CodingKeys: String, CodingKey {
        case id, ref, summary
    }

    init(id: UUID = UUID(), ref: String, summary: String) {
        self.id = id
        self.ref = ref
        self.summary = summary
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        self.ref = (try? c.decode(String.self, forKey: .ref)) ?? ""
        self.summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
    }
}

struct ArticleNote: Identifiable, Codable, Equatable {
    var id: String { noteKey }
    var noteKey: String
    var articleId: String
    var codeId: String
    var codeTitre: String
    var num: String
    var paperRef: String
    var content: String
    var jurisprudences: [JurisprudenceEntry]
    var tags: [String]
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case noteKey, articleId, codeId, codeTitre, num, paperRef, content, jurisprudences, tags, updatedAt
    }

    init(
        noteKey: String,
        articleId: String,
        codeId: String,
        codeTitre: String,
        num: String,
        paperRef: String,
        content: String,
        jurisprudences: [JurisprudenceEntry],
        tags: [String] = [],
        updatedAt: String
    ) {
        self.noteKey = noteKey
        self.articleId = articleId
        self.codeId = codeId
        self.codeTitre = codeTitre
        self.num = num
        self.paperRef = paperRef
        self.content = content
        self.jurisprudences = jurisprudences
        self.tags = tags
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.noteKey = try c.decode(String.self, forKey: .noteKey)
        self.articleId = try c.decode(String.self, forKey: .articleId)
        self.codeId = try c.decode(String.self, forKey: .codeId)
        self.codeTitre = try c.decode(String.self, forKey: .codeTitre)
        self.num = try c.decode(String.self, forKey: .num)
        self.paperRef = (try? c.decode(String.self, forKey: .paperRef)) ?? ""
        self.content = (try? c.decode(String.self, forKey: .content)) ?? ""
        self.jurisprudences = (try? c.decode([JurisprudenceEntry].self, forKey: .jurisprudences)) ?? []
        self.tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        self.updatedAt = (try? c.decode(String.self, forKey: .updatedAt)) ?? ""
    }
}

struct BookmarkItem: Identifiable, Codable, Equatable {
    var id: String { articleId }
    var articleId: String
    var codeId: String
    var codeTitre: String
    var num: String
    var etat: String
    var dateDebut: String
    var dateFin: String
    var tags: [String]
    var updatedAt: String

    enum CodingKeys: String, CodingKey {
        case articleId, codeId, codeTitre, num, etat, dateDebut, dateFin, tags, updatedAt
    }

    init(
        articleId: String,
        codeId: String,
        codeTitre: String,
        num: String,
        etat: String,
        dateDebut: String,
        dateFin: String,
        tags: [String] = [],
        updatedAt: String
    ) {
        self.articleId = articleId
        self.codeId = codeId
        self.codeTitre = codeTitre
        self.num = num
        self.etat = etat
        self.dateDebut = dateDebut
        self.dateFin = dateFin
        self.tags = tags
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.articleId = try c.decode(String.self, forKey: .articleId)
        self.codeId = try c.decode(String.self, forKey: .codeId)
        self.codeTitre = try c.decode(String.self, forKey: .codeTitre)
        self.num = try c.decode(String.self, forKey: .num)
        self.etat = (try? c.decode(String.self, forKey: .etat)) ?? ""
        self.dateDebut = (try? c.decode(String.self, forKey: .dateDebut)) ?? ""
        self.dateFin = (try? c.decode(String.self, forKey: .dateFin)) ?? ""
        self.tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        self.updatedAt = (try? c.decode(String.self, forKey: .updatedAt)) ?? ""
    }
}

struct RecentArticleItem: Identifiable, Codable, Equatable {
    var id: String { articleId }
    var articleId: String
    var codeId: String
    var codeTitre: String
    var codeCourt: String
    var num: String
    var etat: String
    var visitedAt: String
}

struct QuickAccessItem: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var num: String
    var subtitle: String
    var targetCodeId: String? = nil
    var targetCodeCourt: String? = nil
    var articleId: String? = nil

    enum CodingKeys: String, CodingKey {
        case id, num, subtitle, targetCodeId, targetCodeCourt, articleId
    }

    init(
        id: UUID = UUID(),
        num: String,
        subtitle: String,
        targetCodeId: String? = nil,
        targetCodeCourt: String? = nil,
        articleId: String? = nil
    ) {
        self.id = id
        self.num = num
        self.subtitle = subtitle
        self.targetCodeId = targetCodeId
        self.targetCodeCourt = targetCodeCourt
        self.articleId = articleId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? c.decode(UUID.self, forKey: .id)) ?? UUID()
        self.num = (try? c.decode(String.self, forKey: .num)) ?? ""
        self.subtitle = (try? c.decode(String.self, forKey: .subtitle)) ?? ""
        self.targetCodeId = try? c.decode(String.self, forKey: .targetCodeId)
        self.targetCodeCourt = try? c.decode(String.self, forKey: .targetCodeCourt)
        self.articleId = try? c.decode(String.self, forKey: .articleId)
    }
}

struct ArticleSuggestion: Identifiable, Hashable {
    let id: String
    let codeId: String
    let codeTitre: String
    let codeCourt: String
    let num: String
    let etat: String
    let preview: String
}

let defaultQuickAccessByCode: [String: [QuickAccessItem]] = [
    LegiCodeID.civil: [
        QuickAccessItem(num: "1", subtitle: "Entrée en vigueur des lois (1804 & 2004)"),
        QuickAccessItem(num: "1101", subtitle: "Définition du contrat (1804 & 2016)"),
        QuickAccessItem(num: "1104", subtitle: "Bonne foi contractuelle (ordre public)"),
        QuickAccessItem(num: "1134", subtitle: "Ancien art. 1134 (force obligatoire)"),
        QuickAccessItem(num: "1195", subtitle: "Révision pour imprévision (2016 & 2018)"),
        QuickAccessItem(num: "1240", subtitle: "Responsabilité délictuelle (ex-1382)"),
        QuickAccessItem(num: "1382", subtitle: "Ancien art. 1382 (1804–2016)"),
        QuickAccessItem(num: "9", subtitle: "Respect de la vie privée")
    ],
    LegiCodeID.penal: [
        QuickAccessItem(num: "111-3", subtitle: "Principe de légalité des délits et peines"),
        QuickAccessItem(num: "111-4", subtitle: "Interprétation stricte de la loi pénale"),
        QuickAccessItem(num: "112-1", subtitle: "Application de la loi pénale dans le temps"),
        QuickAccessItem(num: "121-3", subtitle: "Intention & Loi Fauchon (3 versions)"),
        QuickAccessItem(num: "122-1", subtitle: "Trouble psychique (1994 & 2014)"),
        QuickAccessItem(num: "122-5", subtitle: "Légitime défense"),
        QuickAccessItem(num: "221-1", subtitle: "Meurtre"),
        QuickAccessItem(num: "311-1", subtitle: "Vol")
    ]
]

enum ReadingFontStyle: String, CaseIterable, Identifiable {
    case sans
    case serif

    var id: String { rawValue }
    var label: String {
        switch self {
        case .sans: return "Sans-serif"
        case .serif: return "Serif (Code papier)"
        }
    }
}

struct UserDataBackup: Codable {
    var version: Int = 1
    var exportedAt: String
    var notes: [String: ArticleNote]
    var bookmarks: [BookmarkItem]
    var highlights: [String: [TextHighlight]]
}

// MARK: - Navigation & Tabs

enum PrimaryNav: Hashable {
    case appHome
    case codeCivil
    case codePenal
    case otherCode(String)
    case bookmarks
    case notes

    var codeId: String? {
        switch self {
        case .codeCivil: return LegiCodeID.civil
        case .codePenal: return LegiCodeID.penal
        case .otherCode(let id): return id
        default: return nil
        }
    }

    static func forCodeId(_ id: String) -> PrimaryNav {
        switch id {
        case LegiCodeID.civil: return .codeCivil
        case LegiCodeID.penal: return .codePenal
        default: return .otherCode(id)
        }
    }
}

enum RouteView: Equatable {
    case appHome
    case codeHome(String)
    case section(codeId: String, sectionId: String)
    case article(articleId: String, notFoundAtDate: String?)
    case search(query: String)
    case bookmarks
    case notes
}

struct AppTab: Identifiable, Equatable {
    let id: String
    var key: String
    var title: String
    var route: RouteView
}

enum SearchStatusFilter: String, CaseIterable, Identifiable {
    case all = "ALL"
    case vigueurDate = "VIGUEUR_DATE"
    case vigueur = "VIGUEUR"
    case abroge = "ABROGE"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .all: return "Toutes les versions"
        case .vigueurDate: return "En vigueur à la date"
        case .vigueur: return "En vigueur aujourd'hui"
        case .abroge: return "Anciennes / Abrogées"
        }
    }
}

enum AppAppearance: String, CaseIterable {
    case system
    case light
    case dark
}

struct KeyDatePreset: Identifiable {
    let id: String
    let title: String
    let displayDate: String
    let isoDate: String
}

let defaultKeyDates: [KeyDatePreset] = [
    KeyDatePreset(id: "2016", title: "Avant réforme des contrats", displayDate: "1er sept. 2016", isoDate: "2016-09-01"),
    KeyDatePreset(id: "2000", title: "Avant loi Fauchon", displayDate: "1er janv. 2000", isoDate: "2000-01-01"),
    KeyDatePreset(id: "1994", title: "Entrée en vigueur Code pénal", displayDate: "1er mars 1994", isoDate: "1994-03-01"),
    KeyDatePreset(id: "1804", title: "Promulgation Code Napoléon", displayDate: "21 mars 1804", isoDate: "1804-03-21")
]


// MARK: - Text Highlights (Fluoteur)

enum HighlightColor: String, Codable, CaseIterable, Identifiable {
    case yellow
    case green
    case pink
    case blue

    var id: String { rawValue }

    var label: String {
        switch self {
        case .yellow: return "Jaune"
        case .green: return "Vert"
        case .pink: return "Rose"
        case .blue: return "Bleu"
        }
    }
}

struct TextHighlight: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var location: Int
    var length: Int
    var color: HighlightColor

    var end: Int { location + length }
}

enum HighlighterTool: Equatable {
    case none
    case color(HighlightColor)
    case eraser
}
