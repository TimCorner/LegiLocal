import Foundation

struct ArticleFiliationItem: Identifiable, Hashable {
    enum Direction: String, Hashable {
        case predecessor
        case successor
        case concordance
    }

    let id: String
    let direction: Direction
    let targetCodeId: String
    let targetCodeCourt: String
    let targetNum: String
    let targetArticleId: String?
    let note: String

    var badgeLabel: String {
        switch direction {
        case .predecessor: return "Ancien art."
        case .successor: return "Nouvel art."
        case .concordance: return "Concordance"
        }
    }
}

enum ArticleFiliation {
    private struct MappingPair {
        let oldNum: String
        let newNums: [String]
        let note: String
    }

    /// Table bidirectionnelle de la réforme du droit des obligations (Ord. n° 2016-131 du 10 févr. 2016, Code civil).
    private static let civil2016Pairs: [MappingPair] = [
        MappingPair(oldNum: "1108", newNums: ["1128"], note: "Conditions de validité du contrat (Ord. 2016)"),
        MappingPair(oldNum: "1109", newNums: ["1130"], note: "Vices du consentement (Ord. 2016)"),
        MappingPair(oldNum: "1110", newNums: ["1132", "1133"], note: "Erreur sur les qualités essentielles (Ord. 2016)"),
        MappingPair(oldNum: "1111", newNums: ["1140"], note: "Violence — principe (Ord. 2016)"),
        MappingPair(oldNum: "1112", newNums: ["1140", "1141"], note: "Caractères de la violence (Ord. 2016)"),
        MappingPair(oldNum: "1113", newNums: ["1142"], note: "Violence exercée par un tiers (Ord. 2016)"),
        MappingPair(oldNum: "1114", newNums: ["1141"], note: "Crainte révérencielle (Ord. 2016)"),
        MappingPair(oldNum: "1115", newNums: ["1143"], note: "Abus de l'état de dépendance / confirmation (Ord. 2016)"),
        MappingPair(oldNum: "1116", newNums: ["1137"], note: "Dol (Ord. 2016)"),
        MappingPair(oldNum: "1131", newNums: ["1162", "1169"], note: "Ex-cause → but licite & contrepartie (Ord. 2016)"),
        MappingPair(oldNum: "1134", newNums: ["1103", "1104", "1193"], note: "Force obligatoire, bonne foi & révocation (Ord. 2016)"),
        MappingPair(oldNum: "1135", newNums: ["1194"], note: "Suites du contrat — équité, usage, loi (Ord. 2016)"),
        MappingPair(oldNum: "1147", newNums: ["1231-1"], note: "Responsabilité contractuelle (Ord. 2016)"),
        MappingPair(oldNum: "1148", newNums: ["1218"], note: "Force majeure en matière contractuelle (Ord. 2016)"),
        MappingPair(oldNum: "1150", newNums: ["1231-3"], note: "Dommage prévisible (Ord. 2016)"),
        MappingPair(oldNum: "1152", newNums: ["1231-5"], note: "Clause pénale (Ord. 2016)"),
        MappingPair(oldNum: "1165", newNums: ["1199"], note: "Effet relatif du contrat (Ord. 2016)"),
        MappingPair(oldNum: "1167", newNums: ["1341-2"], note: "Action paulienne (Ord. 2016)"),
        MappingPair(oldNum: "1184", newNums: ["1217", "1224"], note: "Résolution pour inexécution (Ord. 2016)"),
        MappingPair(oldNum: "1315", newNums: ["1353"], note: "Charge de la preuve (Ord. 2016)"),
        MappingPair(oldNum: "1371", newNums: ["1300"], note: "Quasi-contrats (Ord. 2016)"),
        MappingPair(oldNum: "1376", newNums: ["1302-1"], note: "Répétition de l'indu (Ord. 2016)"),
        MappingPair(oldNum: "1382", newNums: ["1240"], note: "Responsabilité délictuelle pour faute (Ord. 2016)"),
        MappingPair(oldNum: "1383", newNums: ["1241"], note: "Négligence ou imprudence (Ord. 2016)"),
        MappingPair(oldNum: "1384", newNums: ["1242"], note: "Fait d'autrui et des choses (Ord. 2016)"),
        MappingPair(oldNum: "1385", newNums: ["1243"], note: "Fait des animaux (Ord. 2016)"),
        MappingPair(oldNum: "1386", newNums: ["1244"], note: "Ruine des bâtiments (Ord. 2016)")
    ]

    static func staticMatches(codeId: String, numNorm: String) -> [(direction: ArticleFiliationItem.Direction, targetNum: String, note: String)] {
        guard codeId == LegiCodeID.civil else { return [] }
        let norm = numNorm.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !norm.isEmpty else { return [] }

        var results: [(ArticleFiliationItem.Direction, String, String)] = []
        for pair in civil2016Pairs {
            if pair.oldNum == norm {
                for newNum in pair.newNums {
                    results.append((.successor, newNum, pair.note))
                }
            } else if pair.newNums.contains(norm) {
                results.append((.predecessor, pair.oldNum, pair.note))
            }
        }
        return results
    }

    private static let codePhraseMap: [(pattern: String, codeId: String)] = [
        ("code de procedure civile", LegiCodeID.procCivile),
        ("code de procedure penale", LegiCodeID.procPenale),
        ("code de justice administrative", LegiCodeID.justiceAdmin),
        ("code de la consommation", LegiCodeID.consommation),
        ("code de commerce", LegiCodeID.commerce),
        ("code du travail", LegiCodeID.travail),
        ("code civil", LegiCodeID.civil),
        ("code penal", LegiCodeID.penal)
    ]

    static func detectCodeId(fromPhrase text: String) -> String? {
        let folded = text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
            .replacingOccurrences(of: "[\\s\\u{00A0}]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !folded.isEmpty else { return nil }
        for entry in codePhraseMap {
            if folded.contains(entry.pattern) {
                return entry.codeId
            }
        }
        return nil
    }

    static func codeTitle(for codeId: String) -> String {
        allDilaCodeOptions.first(where: { $0.id == codeId })?.titre ?? "Code"
    }

    static func codeCourt(for codeId: String) -> String {
        allDilaCodeOptions.first(where: { $0.id == codeId })?.titreCourt ?? ""
    }
}
